#!/usr/bin/env bash
# Compiles the EcoWatt sketch for the ESP32 with pinned tool, core and library
# versions. Used by .github/workflows/firmware.yml and by the local Docker run
# in firmware/README.md, so both build the same thing.
set -euo pipefail

ARDUINO_CLI_VERSION="1.6.0"
ESP32_CORE_VERSION="3.3.13"
LIBRARIES=("WiFiManager@2.0.17" "PZEM004Tv30@1.2.1")
FQBN="${FQBN:-esp32:esp32:esp32}"
ESP32_INDEX="https://espressif.github.io/arduino-esp32/package_esp32_index.json"

FIRMWARE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN_DIR="${HOME}/.arduino15/bin"

if ! command -v arduino-cli >/dev/null 2>&1; then
  if [ ! -x "${BIN_DIR}/arduino-cli" ]; then
    mkdir -p "${BIN_DIR}"
    curl -fsSL "https://downloads.arduino.cc/arduino-cli/arduino-cli_${ARDUINO_CLI_VERSION}_Linux_64bit.tar.gz" |
      tar -xz -C "${BIN_DIR}" arduino-cli
  fi
  export PATH="${BIN_DIR}:${PATH}"
fi
arduino-cli version

arduino-cli core update-index --additional-urls "${ESP32_INDEX}"
arduino-cli core install "esp32:esp32@${ESP32_CORE_VERSION}" --additional-urls "${ESP32_INDEX}"
arduino-cli lib update-index
arduino-cli lib install "${LIBRARIES[@]}"

arduino-cli compile --fqbn "${FQBN}" --warnings default \
  --additional-urls "${ESP32_INDEX}" "${FIRMWARE_DIR}/esp32_pzem_node"
