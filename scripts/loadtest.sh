#!/usr/bin/env bash
set -euo pipefail

RESULT_FILE=${1:-loadtest-report.md}

HOST_IP=172.21.0.2
HOST_PORT=31482

install_hey() {
  if ! command -v hey >/dev/null 2>&1; then
    echo "Installing hey..."
    curl -sL https://hey-release.s3.us-east-2.amazonaws.com/hey_linux_amd64 -o hey
    chmod +x hey
    sudo mv hey /usr/local/bin/hey
  fi
}

run_test() {
  local host=$1
  local out_file=$2

  echo "Running load test for host ${host}..."
  hey -n 200 -c 20 -H "Host: ${host}" "http://${HOST_IP}:${HOST_PORT}/" > "${out_file}"
}

parse_results() {
  local host=$1
  local out_file=$2

  local rps
  local avg
  local p90
  local p95
  local errors

  rps=$(grep "Requests/sec" "${out_file}" | awk '{print $2}')
  avg=$(grep "Average" -A 2 "${out_file}" | awk '/Average/ {print $2}')
  p90=$(grep "90%" "${out_file}" | awk '{print $2}')
  p95=$(grep "95%" "${out_file}" | awk '{print $2}')
  errors=$(grep "Non-2xx" -m1 "${out_file}" | awk '{print $3}')
  if [[ -z "${errors}" ]]; then
    errors="0"
  fi

  echo "#### ${host}" >> "${RESULT_FILE}"
  echo "- Requests/sec: ${rps}" >> "${RESULT_FILE}"
  echo "- Avg latency (s): ${avg}" >> "${RESULT_FILE}"
  echo "- P90 latency (s): ${p90}" >> "${RESULT_FILE}"
  echo "- P95 latency (s): ${p95}" >> "${RESULT_FILE}"
  echo "- Non-2xx responses: ${errors}" >> "${RESULT_FILE}"
  echo "" >> "${RESULT_FILE}"
}

main() {
  install_hey

  TMP_DIR=$(mktemp -d)
  FOO_OUT="${TMP_DIR}/foo.out"
  BAR_OUT="${TMP_DIR}/bar.out"

  echo "### Load test results" > "${RESULT_FILE}"
  echo "" >> "${RESULT_FILE}"

  run_test "foo.localhost" "${FOO_OUT}"
  run_test "bar.localhost" "${BAR_OUT}"

  parse_results "foo.localhost" "${FOO_OUT}"
  parse_results "bar.localhost" "${BAR_OUT}"

  echo "Load test report written to ${RESULT_FILE}"
}

main "$@"   