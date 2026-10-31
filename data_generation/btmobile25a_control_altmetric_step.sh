#!/bin/bash
# One step of the manual Altmetric Explorer export for the control DOIs
# (written by btmobile25a_control_dois.R).
#   bash data_generation/btmobile25a_control_altmetric_step.sh <done_batch> <expected_rows>
# Files the newest Altmetric download in ~/Downloads as batch_<done>_results.csv,
# checks its row count against the count Explorer showed and that its DOIs belong
# to that batch, then puts the next batch's bare DOIs on the clipboard.
# Use done_batch=0 to only load batch 001.
set -e
cd "$(dirname "$0")/.."
D="$(Rscript -e 'cat(Sys.getenv("data_dir"))')/Altmetric/controls"
n=$1; expected=$2
if [ "$n" -gt 0 ]; then
  f=$(ls -t ~/Downloads/Altmetric*Research\ Outputs*.csv 2>/dev/null | head -1)
  [ -z "$f" ] && { echo "NO DOWNLOAD FOUND"; exit 1; }
  out="$D/Altmetric_pulls/$(printf 'batch_%03d_results.csv' "$n")"
  [ -e "$out" ] && { echo "EXISTS: $out"; exit 1; }
  mv "$f" "$out"
  Rscript -e '
    suppressMessages(library(tidyverse)); a <- commandArgs(TRUE)
    r <- read_csv(a[1], col_types = cols(.default = "c"))
    b <- sub("https://doi.org/", "", read.csv(a[2])$doi)
    ok <- nrow(r) == as.integer(a[3]); inb <- mean(r$DOI %in% b)
    cat(sprintf("batch %s: %d rows (expected %s) %s; %.1f%% of DOIs from this batch\n",
                a[4], nrow(r), a[3], if (ok) "OK" else "MISMATCH", 100 * inb))
    if (!ok || inb < 0.98) quit(status = 1)' \
    "$out" "$D/doi_list/$(printf 'control_doi_batch_%03d.csv' "$n")" "$expected" "$n"
fi
next=$((n + 1))
nf="$D/doi_list/$(printf 'control_doi_batch_%03d.csv' "$next")"
if [ -f "$nf" ]; then
  Rscript -e 'x <- read.csv(commandArgs(TRUE)[1]); cat(sub("^https://doi.org/", "", x$doi), sep = "\n")' "$nf" | pbcopy
  echo "clipboard: batch $next ($(pbpaste | wc -l | tr -d ' ') DOIs; last $(pbpaste | tail -1))"
else
  echo "ALL BATCHES DONE"
fi
