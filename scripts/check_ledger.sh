#!/usr/bin/env bash

# 5-phase CI quality gate for the payment ledger repository.
# Exit code 0 = every check passed, 1 = at least one check failed.

failures=0

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then
      echo "[PASS] Directory exists: $dir"
    else
      echo "[FAIL] Missing directory: $dir"
      failures=$(( failures + 1 ))
    fi
  done

  if [[ -f tests/expected_output.txt ]]; then
    echo "[PASS] File exists: tests/expected_output.txt"
  else
    echo "[FAIL] Missing file: tests/expected_output.txt"
    failures=$(( failures + 1 ))
  fi
}

check_scripts() {
  local script first_line
  local script_count=0

  for script in scripts/*.sh; do
    [[ -e "$script" ]] || continue
    script_count=$(( script_count + 1 ))

    first_line=$(head -n 1 "$script")
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      echo "[PASS] Valid shebang: $script"
    else
      echo "[FAIL] Invalid shebang in $script (found: '$first_line')"
      failures=$(( failures + 1 ))
    fi

    if [[ -x "$script" ]]; then
      echo "[PASS] Executable: $script"
    else
      echo "[FAIL] Not executable: $script"
      failures=$(( failures + 1 ))
    fi

    if bash -n "$script" 2>/dev/null; then
      echo "[PASS] Syntax OK: $script"
    else
      echo "[FAIL] Syntax error: $script"
      failures=$(( failures + 1 ))
    fi
  done

  if [[ "$script_count" -eq 0 ]]; then
    echo "[FAIL] No shell scripts found in scripts/"
    failures=$(( failures + 1 ))
  fi
}

check_secrets() {
  local matches

  if matches=$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ 2>/dev/null); then
    echo "[FAIL] Secret pattern detected in tracked data or scripts:"
    echo "$matches"
    failures=$(( failures + 1 ))
  else
    echo "[PASS] No secret patterns (CARD_NUMBER=, CVV=, SECRET_KEY=) found"
  fi
}

check_batches() {
  local file row tx_id category status amount extra line_number
  local batch_count=0

  for file in batches/*.csv; do
    [[ -e "$file" ]] || continue
    batch_count=$(( batch_count + 1 ))

    if [[ -s "$file" ]]; then
      echo "[PASS] Non-empty batch file: $file"
    else
      echo "[FAIL] Empty batch file: $file"
      failures=$(( failures + 1 ))
    fi

    line_number=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      line_number=$(( line_number + 1 ))
      [[ -z "$tx_id" && -z "$category" && -z "$status" && -z "$amount" && -z "$extra" ]] && continue

      if [[ -z "$tx_id" || -z "$category" || -z "$status" || -z "$amount" || -n "$extra" ]]; then
        echo "[FAIL] $file line $line_number: expected exactly 4 non-empty columns, got '$tx_id,$category,$status,$amount${extra:+,$extra}'"
        failures=$(( failures + 1 ))
        continue
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $file line $line_number: invalid status '$status'"
        failures=$(( failures + 1 ))
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $file line $line_number: invalid amount '$amount'"
        failures=$(( failures + 1 ))
      fi
    done < "$file"
  done

  if [[ "$batch_count" -eq 0 ]]; then
    echo "[FAIL] No CSV files found in batches/"
    failures=$(( failures + 1 ))
  fi
}

check_functional_test() {
  local diff_output

  if [[ ! -x scripts/generate_ledger.sh ]]; then
    echo "[FAIL] Cannot run functional test: scripts/generate_ledger.sh is missing or not executable"
    failures=$(( failures + 1 ))
    return
  fi

  diff_output=$(diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt)

  if [[ -z "$diff_output" ]]; then
    echo "[PASS] Functional test: generated report matches tests/expected_output.txt"
  else
    echo "[FAIL] Functional test: generated report does not match tests/expected_output.txt"
    echo "$diff_output"
    failures=$(( failures + 1 ))
  fi
}

echo "=================================================="
echo " Payment Ledger CI Quality Gate"
echo "=================================================="

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo "=================================================="
if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
