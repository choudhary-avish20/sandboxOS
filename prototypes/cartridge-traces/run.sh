#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Share the original CPU and its regression checks without editing the baseline.
cat ../s8-v0.1/S8.swift Probes.swift Validation.swift Motherboard.swift Scheduler.swift ScheduleChecks.swift | swift -
