#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
Scripts/test.sh --filter shortDemo | swift Scripts/demo.swift
