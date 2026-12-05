"""Numerical parity gate for all three converted inference graphs on macOS."""
import argparse
import json
from pathlib import Path

import coremltools as ct
import numpy as np
import torch
from PIL import Image, ImageOps

from convert_coreml import MODELS, RGBPixelInput


def letterbox(path):
    image = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    ratio = 224 / max(image.size)
    scaled = image.resize(tuple(max(1, round(x * ratio)) for x in image.size), Image.Resampling.BILINEAR)
    square = Image.new("RGB", (224, 224), (127, 127, 127))
    square.paste(scaled, ((224 - scaled.width) // 2, (224 - scaled.height) // 2))
    return square


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reference-dir", type=Path, required=True)
    ap.add_argument("--input-dir", type=Path, default=Path("model"))
    ap.add_argument("--package-dir", type=Path, default=Path("PlantQuest/Models"))
    ap.add_argument("--report", type=Path, default=Path("model/coreml-parity.json"))
    args = ap.parse_args()
    images = []
    for path in sorted(args.reference_dir.iterdir()):
        try:
            images.append((path.name, letterbox(path)))
        except (OSError, ValueError):
            continue
    if not images:
        raise RuntimeError("No readable reference images")
    results = []
    for source, package, output in MODELS:
        graph = RGBPixelInput(torch.jit.load(str(args.input_dir / source), map_location="cpu").eval()).eval()
        core = ct.models.MLModel(str(args.package_dir / package), compute_units=ct.ComputeUnit.CPU_ONLY)
        for name, image in images:
            tensor = torch.from_numpy(np.array(image).copy()).permute(2, 0, 1).unsqueeze(0).float()
            with torch.inference_mode():
                expected = graph(tensor).numpy()
            actual = core.predict({"image": image})[output]
            if actual.shape != expected.shape:
                raise RuntimeError(f"{source} output shape changed: {actual.shape}")
            error = float(np.max(np.abs(expected - actual)))
            results.append({"model": source, "photo": name, "maxAbsoluteError": error})
            print(source, name, error, flush=True)
            if error > 1e-5:
                raise RuntimeError(f"{source} exceeds the contract's 1e-5 parity tolerance")
    args.report.write_text(json.dumps({"precision": "float32", "computeUnits": "cpuOnly", "results": results}, indent=2) + "\n")


if __name__ == "__main__":
    main()
