"""Convert the pinned PlantQuest V3 TorchScript inference artifacts on macOS.

The source graphs expect ImageNet-normalized tensors. Core ML ImageType accepts
RGB pixels; this wrapper embeds the *per-channel* normalization in each graph.
Crop, EXIF orientation, and 224-square letterboxing remain the app's job.

Example:
    python scripts/convert_coreml.py --input-dir model --output-dir PlantQuest/Models
"""

from __future__ import annotations

import argparse
from pathlib import Path

import coremltools as ct
import torch
from torch import nn


MODELS = (
    ("species-v3.0.0.pt", "PQSpecies.mlpackage", "speciesScores"),
    ("plant_gate.pt", "PQPlantGate.mlpackage", "plantScores"),
    ("organs.pt", "PQOrgans.mlpackage", "organPixelScores"),
)


class RGBPixelInput(nn.Module):
    def __init__(self, model: torch.jit.ScriptModule):
        super().__init__()
        self.model = model
        self.register_buffer("mean", torch.tensor([0.485, 0.456, 0.406]).view(1, 3, 1, 1))
        self.register_buffer("std", torch.tensor([0.229, 0.224, 0.225]).view(1, 3, 1, 1))

    def forward(self, pixels: torch.Tensor) -> torch.Tensor:
        return self.model((pixels / 255.0 - self.mean) / self.std)


def convert(source: Path, destination: Path, output_name: str) -> None:
    graph = torch.jit.load(str(source), map_location="cpu").eval()
    wrapper = RGBPixelInput(graph).eval()
    sample = torch.full((1, 3, 224, 224), 127.0)
    with torch.inference_mode():
        traced = torch.jit.trace(wrapper, sample)
        expected = wrapper(sample)
        actual = traced(sample)
    if expected.shape != actual.shape or not torch.allclose(expected, actual, atol=1e-5):
        raise RuntimeError(f"TorchScript wrapper changed {source.name} output")

    package = ct.convert(
        traced,
        inputs=[ct.ImageType(name="image", shape=sample.shape, color_layout=ct.colorlayout.RGB)],
        outputs=[ct.TensorType(name=output_name)],
        convert_to="mlprogram",
        minimum_deployment_target=ct.target.iOS18,
        compute_precision=ct.precision.FLOAT32,
    )
    if destination.exists():
        raise FileExistsError(f"Refusing to replace existing package: {destination}")
    package.save(str(destination))
    print(f"{source.name} -> {destination} ({tuple(expected.shape)})", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-dir", type=Path, default=Path("model"))
    parser.add_argument("--output-dir", type=Path, default=Path("PlantQuest/Models"))
    parser.add_argument("--only", choices=[name for name, _, _ in MODELS])
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for filename, package, output_name in MODELS:
        if args.only is None or args.only == filename:
            source = args.input_dir / filename
            if not source.is_file():
                raise FileNotFoundError(source)
            convert(source, args.output_dir / package, output_name)


if __name__ == "__main__":
    main()
