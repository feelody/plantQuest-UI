#!/usr/bin/env python3
"""Validate a returned calibration release and install its rules atomically."""
import argparse
import json
import math
import os
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def validate(document, plants, tasks, reports_root=None):
    if document.get("version") != "plantquest-phenology-v1" or not document.get("releaseVersion"):
        raise ValueError("Unsupported or unversioned calibration release")
    by_task = {task["id"]: task for task in tasks["tasks"]}
    by_species = {species: plant for plant in plants["plants"] for species in plant["modelIDs"]}
    rules = document.get("rules")
    if not isinstance(rules, list):
        raise ValueError("rules must be an array")
    seen_ids = set()
    seen_keys = set()
    for rule in rules:
        key = (rule["taskID"], rule["speciesID"], rule["city"], rule["windowID"], rule.get("observedStageID"))
        if not rule["id"] or rule["id"] in seen_ids or key in seen_keys:
            raise ValueError("Empty or duplicate rule identity")
        seen_ids.add(rule["id"])
        seen_keys.add(key)
        plant = by_species[rule["speciesID"]]
        task = by_task[rule["taskID"]]
        if plant["id"] not in task["speciesIDs"]:
            raise ValueError("Rule species does not match observation topic")
        if rule["city"] not in {"杭州市", "上海市"}:
            raise ValueError("Uncovered weather region")
        schedule = task.get("schedule") or {}
        if rule["windowID"] == "evidence":
            if rule.get("observedStageID") not in (schedule.get("evidenceFollowUp") or {}).get("observedStageIDs", []):
                raise ValueError("Evidence rule must name a supported observedStageID")
        elif not any(window["id"] == rule["windowID"] and window["city"] == rule["city"]
                     for window in schedule.get("windows", [])):
            raise ValueError("Rule must target an existing local observation window")
        thermal = rule["thermal"]
        result = rule["validation"]
        if thermal.get("calibrated") is not True or not thermal.get("version"):
            raise ValueError("Thermal parameters must carry validated version")
        if not thermal.get("sourceURLs") or not all(url.startswith("https://") for url in thermal["sourceURLs"]):
            raise ValueError("Provide source URLs")
        from datetime import date
        month_day = thermal["startMonthDay"]
        date(2024, month_day // 100, month_day % 100)
        values = [thermal[k] for k in ("baseTemperature", "lowerDegreeDays", "upperDegreeDays")]
        if not all(type(value) in (int, float) and math.isfinite(value) for value in values) or values[1] <= 0 or values[2] < values[1]:
            raise ValueError("Invalid thermal range")
        if thermal.get("direction", "warming") not in {"warming", "cooling"}:
            raise ValueError("Thermal direction must be warming or cooling")
        daylight = thermal.get("maximumDaylightHours")
        if daylight is not None and (type(daylight) not in (int, float) or not math.isfinite(daylight) or not 0 <= daylight <= 24):
            raise ValueError("Invalid photoperiod constraint")
        baseline, score = result["baselineIntervalScore"], result["modelIntervalScore"]
        if not all(type(value) in (int, float) and math.isfinite(value) for value in [baseline, score]):
            raise ValueError("Invalid backtest metrics")
        if baseline <= 0 or score < 0 or score > 0.9 * baseline or result["sampleCount"] < 50:
            raise ValueError("Backtest fails the candidate release threshold")
        if not result["heldOutYears"] or not result["heldOutSites"] or not result["report"]:
            raise ValueError("Missing grouped held-out evaluation provenance")
        if reports_root:
            report = (reports_root / result["report"]).resolve()
            if not report.is_relative_to(reports_root.resolve()) or not report.is_file():
                raise ValueError("Backtest report missing or outside release directory")
    return len(rules)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", type=Path, required=True, help="phenology directory with rules.json and validation reports")
    parser.add_argument("--validate-only", action="store_true")
    parser.add_argument("--output", type=Path, default=ROOT / "PlantQuest/Resources/Content/plant-phenology-rules.json")
    args = parser.parse_args()
    source = json.loads((args.release / "rules.json").read_text(encoding="utf-8"))
    plants = json.loads((ROOT / "PlantQuest/Resources/Content/v6-plants.json").read_text(encoding="utf-8"))
    tasks = json.loads((ROOT / "PlantQuest/Resources/Content/v6-tasks.json").read_text(encoding="utf-8"))
    count = validate(source, plants, tasks, args.release)
    if not args.validate_only:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=args.output.parent, delete=False) as handle:
            temporary = Path(handle.name)
            json.dump(source, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
        try:
            os.replace(temporary, args.output)
        finally:
            temporary.unlink(missing_ok=True)
    print(json.dumps({"valid": True, "ruleCount": count, "installed": not args.validate_only}))


if __name__ == "__main__":
    main()
