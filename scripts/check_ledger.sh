#!/usr/bin/env bash

failures=0

fail() {
  echo "[FAIL] $1" >&2
  failures=$(( failures + 1 ))
}

check_structure() {
  echo "== Phase 1: Structure =="
  local d
  for d in batches scripts tests/sample_batches; do
    if [[ -d "$d" ]]; then echo "[PASS] directory $d"; else fail "missing directory $d"; fi
  done
  if [[ -f tests/expected_output.txt ]]; then
    echo "[PASS] file tests/expected_output.txt"
  else
    fail "missing file tests/expected_output.txt"
  fi
}

check_scripts() {
  echo "== Phase 2: Script hygiene & syntax =="
  local script first_line
  for script in scripts/*.sh; do
    first_line="$(head -n 1 "$script")"
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      echo "[PASS] shebang $script"
    else
      fail "bad shebang in $script"
    fi
    if [[ -x "$script" ]]; then echo "[PASS] executable $script"; else fail "$script is not executable"; fi
    if bash -n "$script"; then echo "[PASS] syntax $script"; else fail "syntax error in $script"; fi
  done
}

check_secrets() {
  echo "== Phase 3: Secret scan =="
  local hits
  hits="$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ || true)"
  if [[ -n "$hits" ]]; then
    echo "$hits" >&2
    fail "possible secret found"
  else
    echo "[PASS] no secrets found"
  fi
}

check_batches() {
  echo "== Phase 4: CSV schema validation =="
  local file tx_id category status amount extra line_no
  for file in batches/*.csv; do
    if [[ ! -s "$file" ]]; then fail "$file is empty"; continue; fi
    line_no=0
    while IFS=, read -r tx_id category status amount extra; do
      line_no=$(( line_no + 1 ))
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        fail "$file:$line_no wrong column count"; continue
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$file:$line_no invalid status '$status'"
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$file:$line_no invalid amount '$amount'"
      fi
    done < "$file"
    echo "[INFO] checked $file"
  done
}

check_functional_test() {
  echo "== Phase 5: Functional test =="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[PASS] report matches expected output"
  else
    fail "generated report differs from tests/expected_output.txt"
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
