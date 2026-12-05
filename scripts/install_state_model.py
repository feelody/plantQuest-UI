#!/usr/bin/env python3
"""Validate, convert and atomically install a returned optional state model on Mac.

python scripts/install_state_model.py --release /path/to/returned/state --validate-only
python scripts/install_state_model.py --release /path/to/returned/state
"""
import argparse
import json
import math
import os
import shutil
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def validate_io(release, base):
    io = json.loads((release / "model-io.json").read_text(encoding="utf-8"))
    if (io.get("version") != base["version"] or io.get("input", {}).get("shape") != [1, 3, 224, 224]
            or io["input"].get("range") != [0, 1]
            or [o.get("name") for o in io.get("outputs", [])] != ["stateLogits", "visibilityLogits"]
            or [o.get("shape") for o in io["outputs"]] != [[1, 16], [1, 6]]):
        raise ValueError("State graph input/output contract differs from state-v1")
    if not (release / "model.pt").is_file():
        raise ValueError("Missing returned model.pt")


def read_contract(release, base_path):
    base = json.loads(base_path.read_text(encoding="utf-8"))
    delivered = json.loads((release / "labels.json").read_text(encoding="utf-8"))
    if "stateLogits" in delivered:
        labels = delivered["stateLogits"]
        visibility = delivered["visibilityLogits"]
    else:
        labels = [item["id"] if isinstance(item, dict) else item for item in delivered["labels"]]
        visibility = delivered["visibilityLabels"]
    if labels != base["labels"] or visibility != base["visibilityLabels"]:
        raise ValueError("Returned output ordering differs from plantquest-state-v1")
    calibration = json.loads((release / "thresholds.json").read_text(encoding="utf-8"))
    version = calibration.get("modelVersion")
    if not isinstance(version, str) or not version.strip() or version == "not-installed":
        raise ValueError("thresholds.json requires a unique nonempty modelVersion")
    if "bySpecies" in calibration:
        by_species = calibration["bySpecies"]
        enabled = {species: [] for species in base["speciesLabels"]}
        for species, settings in by_species.items():
            if species not in base["speciesLabels"] or set(settings) != set(labels):
                raise ValueError("Unknown species or incomplete directional thresholds")
            for label, setting in settings.items():
                if type(setting.get("productionEnabled")) is not bool:
                    raise ValueError("productionEnabled must be boolean")
                for field in ("enabledDirections", "candidateDirections"):
                    directions = setting.get(field)
                    if not isinstance(directions, dict) or set(directions) != {"present", "absent"} or any(type(v) is not bool for v in directions.values()):
                        raise ValueError("Explicit present/absent directions required")
                live = setting["enabledDirections"]
                candidate = setting["candidateDirections"]
                if setting["productionEnabled"] != any(live.values()):
                    raise ValueError("Production bit and enabled directions disagree")
                if any(live.values()) or any(candidate.values()):
                    if label not in base["speciesLabels"][species]:
                        raise ValueError("Label not applicable to species")
                    keys = ["visibility"]
                    if live["present"] or candidate["present"]: keys.append("positive")
                    if live["absent"] or candidate["absent"]: keys.append("negative")
                    if any(type(setting.get(k)) not in (int, float) or not math.isfinite(setting[k]) or not 0 <= setting[k] <= 1 for k in keys):
                        raise ValueError("Missing finite directional threshold")
                if setting["productionEnabled"]: enabled[species].append(label)
        # Keep per-species thresholds and pending bits verbatim. Suggestions
        # never gain production status just because this model is installed.
        base.update(modelVersion=version, bySpecies=by_species, enabledLabelsBySpecies=enabled)
        base["thresholds"] = {label: {"productionEnabled": False, "positive": None, "negative": None, "visibility": None} for label in labels}
        validate_io(release, base)
        return base
    base.pop("bySpecies", None)
    thresholds = calibration["thresholds"]
    if set(thresholds) != set(labels):
        raise ValueError("Provide every label threshold, including disabled labels")
    enabled = 0
    for label in labels:
        threshold = thresholds[label]
        if type(threshold.get("productionEnabled")) is not bool:
            raise ValueError(f"productionEnabled must be boolean: {label}")
        if not threshold["productionEnabled"]:
            continue
        enabled += 1
        numbers = [threshold.get(key) for key in ("negative", "positive", "visibility")]
        if not all(type(value) in (float, int) and math.isfinite(value) and 0 <= value <= 1 for value in numbers):
            raise ValueError(f"Missing finite calibrated thresholds: {label}")
        if numbers[0] >= numbers[1]:
            raise ValueError(f"Negative threshold must precede positive threshold: {label}")
    if not enabled:
        raise ValueError("No validated labels enabled in returned release")
    enabled_by_species = calibration.get("enabledLabelsBySpecies")
    if not isinstance(enabled_by_species, dict) or not any(enabled_by_species.values()):
        raise ValueError("Provide the independently validated enabledLabelsBySpecies matrix")
    for species, enabled_labels in enabled_by_species.items():
        if species not in base["speciesLabels"] or not isinstance(enabled_labels, list) or len(set(enabled_labels)) != len(enabled_labels):
            raise ValueError("Unknown or repeated species/label enablement")
        if not set(enabled_labels).issubset(base["speciesLabels"][species]):
            raise ValueError("Enabled label is not applicable to species")
        if not all(thresholds[label]["productionEnabled"] for label in enabled_labels):
            raise ValueError("Species cannot enable a globally disabled label")
    io = json.loads((release / "model-io.json").read_text(encoding="utf-8"))
    if io.get("version") != base["version"] or io.get("input", {}).get("shape") != [1, 3, 224, 224]:
        raise ValueError("model-io.json must describe plantquest-state-v1 NCHW [1,3,224,224]")
    if [output.get("name") for output in io.get("outputs", [])] != ["stateLogits", "visibilityLogits"]:
        raise ValueError("Expected ordered tuple stateLogits, visibilityLogits")
    if [output.get("shape") for output in io["outputs"]] != [[1, 16], [1, 6]]:
        raise ValueError("Output dimensions differ from state-v1")
    if io["input"].get("range") != [0, 1]:
        raise ValueError("State graph must take RGB 0..1 with normalization embedded")
    if not (release / "model.pt").is_file():
        raise ValueError("Missing returned TorchScript model.pt")
    base.update(modelVersion=version, thresholds=thresholds, enabledLabelsBySpecies=enabled_by_species)
    return base


def install(release, destination, base_path, replace=False):
    import coremltools as ct
    import numpy as np
    import torch
    from PIL import Image, ImageOps

    contract = read_contract(release, base_path)
    graph_path = release / "model-coreml-trace.pt"
    if not graph_path.exists(): graph_path = release / "model.pt"
    graph = torch.jit.load(str(graph_path), map_location="cpu").eval()
    references = sorted(path for path in (release / "reference-inputs").rglob("*")
                        if path.suffix.lower() in {".jpg", ".jpeg", ".png", ".npy"})
    if not references:
        raise ValueError("Provide real reference-inputs/*.jpg or *.png for conversion parity")
    target = destination / "PQPlantState.mlpackage"
    manifest = destination / "plant-state-contract.json"
    if target.exists() and not replace:
        raise FileExistsError("Existing state package; inspect it before explicitly using --replace")
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".state-install-", dir=destination) as directory:
        temporary = Path(directory)
        example = torch.full((1, 3, 224, 224), 127.0 / 255)
        with torch.inference_mode():
            outputs = graph(example)
        if not isinstance(outputs, tuple) or [list(value.shape) for value in outputs] != [[1, 16], [1, 6]]:
            raise ValueError("TorchScript must return tuple(stateLogits, visibilityLogits)")
        model = ct.convert(graph, inputs=[ct.ImageType(name="image", shape=example.shape, scale=1 / 255,
                            color_layout=ct.colorlayout.RGB)],
                           outputs=[ct.TensorType(name="stateLogits"), ct.TensorType(name="visibilityLogits")],
                           convert_to="mlprogram", minimum_deployment_target=ct.target.iOS18,
                           compute_precision=ct.precision.FLOAT32)
        model.user_defined_metadata["plantquestContract"] = contract["version"]
        model.user_defined_metadata["plantquestModelVersion"] = contract["modelVersion"]
        package = temporary / "PQPlantState.mlpackage"
        model.save(str(package))
        runtime = ct.models.MLModel(str(package), compute_units=ct.ComputeUnit.CPU_ONLY)
        parity = []
        for path in references:
            if path.suffix.lower() == ".npy":
                array = np.load(path, allow_pickle=False)
                if array.shape != (1, 3, 224, 224) or array.dtype != np.float32 or not np.isfinite(array).all() or array.min() < 0 or array.max() > 1:
                    raise ValueError("Invalid reference tensor")
                pixels = np.rint(array[0].transpose(1, 2, 0) * 255).astype(np.uint8)
                if not np.array_equal(array, pixels.transpose(2, 0, 1).astype(np.float32)[None] / 255):
                    raise ValueError("Reference is not byte-representable")
                square = Image.fromarray(pixels)
                tensor = torch.from_numpy(array)
            else:
                with Image.open(path) as source:
                    image = ImageOps.exif_transpose(source).convert("RGB")
                ratio = 224 / max(image.size)
                image = image.resize(tuple(max(1, round(size * ratio)) for size in image.size), Image.Resampling.BILINEAR)
                square = Image.new("RGB", (224, 224), (127, 127, 127))
                square.paste(image, ((224 - image.width) // 2, (224 - image.height) // 2))
                tensor = torch.from_numpy(np.array(square).copy()).permute(2, 0, 1).unsqueeze(0).float() / 255
            with torch.inference_mode():
                expected = graph(tensor)
            actual = runtime.predict({"image": square})
            if not isinstance(expected, tuple) or len(expected) != 2:
                raise ValueError("Graph output tuple changed on reference input")
            expected_arrays = []
            actual_arrays = []
            for index, (name, shape) in enumerate(zip(["stateLogits", "visibilityLogits"], [[1, 16], [1, 6]])):
                value = np.asarray(actual[name])
                original = expected[index].detach().cpu().numpy()
                if list(value.shape) != shape or list(original.shape) != shape or not np.isfinite(value).all() or not np.isfinite(original).all():
                    raise ValueError("Invalid reference output shape or finite range")
                error = float(np.max(np.abs(value - original)))
                if error > 1e-4:
                    raise ValueError(f"Core ML parity failed for {path.name}/{name}: {error}")
                parity.append({"photo": path.name, "output": name, "maxAbsoluteError": error})
                expected_arrays.append(original.reshape(-1))
                actual_arrays.append(value.reshape(-1))
            # Identical accepted/rejected decisions matter even for tiny errors
            # near class and visibility thresholds.
            def decisions(arrays):
                scores = [1 / (1 + np.exp(-np.clip(array, -700, 700))) for array in arrays]
                result = []
                if "bySpecies" in contract:
                    for settings in contract["bySpecies"].values():
                        for research in (False, True):
                            for index, label in enumerate(contract["labels"]):
                                t = settings[label]
                                d = t["candidateDirections" if research else "enabledDirections"]
                                organ = contract["visibilityLabels"].index(contract["requiredVisibility"][label])
                                decision = "unknown"
                                if t["visibility"] is not None and scores[1][organ] >= t["visibility"]:
                                    if d["present"] and t["positive"] is not None and scores[0][index] >= t["positive"]: decision = "present"
                                    elif d["absent"] and t["negative"] is not None and scores[0][index] <= t["negative"]: decision = "absent"
                                result.append(decision)
                    return result
                for index, label in enumerate(contract["labels"]):
                    threshold = contract["thresholds"][label]
                    if not threshold["productionEnabled"]:
                        result.append("disabled")
                        continue
                    organ = contract["visibilityLabels"].index(contract["requiredVisibility"][label])
                    if scores[1][organ] < threshold["visibility"]:
                        result.append("unknown")
                    elif scores[0][index] >= threshold["positive"]:
                        result.append("present")
                    elif scores[0][index] <= threshold["negative"]:
                        result.append("absent")
                    else:
                        result.append("unknown")
                return result
            if decisions(expected_arrays) != decisions(actual_arrays):
                raise ValueError(f"Threshold decision changed after conversion: {path.name}")
        new_manifest = temporary / "plant-state-contract.json"
        new_manifest.write_text(json.dumps(contract, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        # Keep both previous artifacts until the pair is successfully installed.
        backup_package = temporary / "previous.mlpackage"
        backup_manifest = temporary / "previous-contract.json"
        if manifest.exists():
            shutil.copy2(manifest, backup_manifest)
        moved_old = False
        installed_new = False
        try:
            if target.exists():
                target.rename(backup_package)
                moved_old = True
            package.rename(target)
            installed_new = True
            os.replace(new_manifest, manifest)
        except BaseException:
            if installed_new:
                shutil.rmtree(target)
            if moved_old:
                backup_package.rename(target)
            if backup_manifest.exists():
                os.replace(backup_manifest, manifest)
            raise
        report = {"modelVersion": contract["modelVersion"], "referenceCount": len(references),
                  "precision": "float32", "maxErrorLimit": 1e-4, "results": parity}
        (destination / "plant-state-parity.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", required=True, type=Path)
    parser.add_argument("--output-dir", type=Path, default=ROOT / "PlantQuest/Models")
    parser.add_argument("--base-contract", type=Path, default=ROOT / "PlantQuest/Models/plant-state-contract.json")
    parser.add_argument("--validate-only", action="store_true")
    parser.add_argument("--replace", action="store_true")
    args = parser.parse_args()
    contract = read_contract(args.release, args.base_contract)
    if args.validate_only:
        print(json.dumps({"valid": True, "modelVersion": contract["modelVersion"], "converted": False}))
    else:
        print(json.dumps(install(args.release, args.output_dir, args.base_contract, args.replace), indent=2))


if __name__ == "__main__":
    main()
