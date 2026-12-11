#!/usr/bin/env bash

# Reusable payment ledger report generator.
# Usage: ./scripts/generate_ledger.sh [target_dir]   (default: batches)

target_dir="${1:-batches}"
maintainer_id="241009062"
high_value_limit=600

if [[ ! -d "$target_dir" ]]; then
  echo "ERROR: target directory '$target_dir' does not exist." >&2
  exit 1
fi

shopt -s nullglob
csv_files=("$target_dir"/*.csv)
shopt -u nullglob

if [[ ${#csv_files[@]} -eq 0 ]]; then
  echo "ERROR: no .csv files found in '$target_dir'." >&2
  exit 1
fi

declare -A cat_tx=()
declare -A cat_approved=()
declare -A cat_issues=()

total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount || [[ -n "$tx_id" ]]; do
    [[ -z "$tx_id" ]] && continue
    total_tx=$(( total_tx + 1 ))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))

    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$(( approved_volume + amount ))
      cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
    fi

    if [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      total_issues=$(( total_issues + 1 ))
      cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
    fi

    if (( amount > high_value_limit )); then
      high_value_tx=$(( high_value_tx + 1 ))
    fi
  done < "$filepath"
done

echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $total_issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"

for category in "${!cat_tx[@]}"; do
  cat_approved_count=${cat_approved["$category"]:-0}
  cat_issue_count=${cat_issues["$category"]:-0}
  marker="[CLEAR]"
  if (( cat_issue_count > 0 )); then
    marker="[REVIEW]"
  fi
  echo "-$category: ${cat_tx[$category]} transactions (\$$cat_approved_count approved, $cat_issue_count issues) $marker"
done | sort
CARD_NUMBER=4111-2222-3333-4444
