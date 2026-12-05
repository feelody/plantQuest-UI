"""Pin the model repository's labels and calibrated thresholds for the iOS adapter."""
import argparse
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model-repo", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=Path("PlantQuest/Models/recognition-contract.json"))
    args = parser.parse_args()
    def read(relative):
        return json.loads((args.model_repo / relative).read_text())
    calibration = read("Models/species/calibration.json")
    gate = read("Models/plant-gate/calibration.json")
    organs = read("Models/auxiliary/calibration.json")
    contract = {
        "version": read("Models/species/manifest.json")["release_tag"],
        "labels": read("Models/species/labels.json")["speciesScores"],
        "confirmThreshold": calibration["confirmThreshold"],
        "blockedSpeciesIds": calibration["blockedSpeciesIds"],
        "minMargin": calibration["minMargin"], "maxEntropy": calibration["maxEntropy"],
        "candidateThreshold": 0.01, "conflictThreshold": 0.65,
        "photoEvidenceThreshold": 0.60, "maxEvidenceRounds": 3,
        "nonplantMaxPlantProbability": gate["nonplantMaxPlantProbability"],
        "notPlantCalibrated": gate["validated"],
        "organPixelThreshold": organs["pixelThreshold"],
        "supportedPixelClasses": organs["supportedPixelClasses"],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(contract, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
