#!/bin/bash

# Configuration
SOURCE_TASKLIST="tasklist_missing_missing.txt"
LINES_PER_CHUNK=28
SPLIT_DIR="split_tasks"
TEMPLATE="slurm_regrid_taskfarmer.sh"

# 1. Clean up and Re-split
echo "Cleaning up $SPLIT_DIR and splitting $SOURCE_TASKLIST..."
mkdir -p "$SPLIT_DIR"
rm -f "$SPLIT_DIR"/tasklist_chunk_*.txt
split -l $LINES_PER_CHUNK -d --additional-suffix=.txt "$SOURCE_TASKLIST" "$SPLIT_DIR/tasklist_chunk_"

# 2. Loop through created chunks and submit
for CHUNK_FILE in "$SPLIT_DIR"/tasklist_chunk_*.txt; do

    # TMP skip SUFFIX 10, 11, ... 19 for now
    SUFFIX=$(basename "$CHUNK_FILE" .txt | sed 's/tasklist_chunk_//')
    if [[ "$SUFFIX" =~ ^1[0-9]$ ]]; then
        echo "Skipping chunk $SUFFIX"
        continue
    fi

    # Extract suffix (e.g., 00, 01)
    SUFFIX=$(basename "$CHUNK_FILE" .txt | sed 's/tasklist_chunk_//')
    
    # --- Submit Job 1 (A) ---
    SUBMIT_FILE_A="submit_regrid_${SUFFIX}_A.sh"
    cp "$TEMPLATE" "$SUBMIT_FILE_A"
    
    sed -i "s/^#SBATCH --job-name=.*/#SBATCH --job-name=regrid_${SUFFIX}A/" "$SUBMIT_FILE_A"
    sed -i "/# Load taskfarmer module/a export TASKLIST=\"$CHUNK_FILE\"" "$SUBMIT_FILE_A"
    
    echo "Submitting Job A: $SUBMIT_FILE_A for $CHUNK_FILE"
    JOB_A_OUT=$(sbatch "$SUBMIT_FILE_A")
    JOB_A_ID=$(echo "$JOB_A_OUT" | awk '{print $4}')
    echo "Job A ID: $JOB_A_ID"

    # --- Submit Job 2 (B) - Chained to Job A ---
    SUBMIT_FILE_B="submit_regrid_${SUFFIX}_B.sh"
    cp "$TEMPLATE" "$SUBMIT_FILE_B"
    
    sed -i "s/^#SBATCH --job-name=.*/#SBATCH --job-name=regrid_${SUFFIX}B/" "$SUBMIT_FILE_B"
    # Add dependency line for Job B
    sed -i "/#SBATCH --job-name=/a #SBATCH --dependency=afterany:${JOB_A_ID}" "$SUBMIT_FILE_B"
    
    sed -i "/# Load taskfarmer module/a export TASKLIST=\"$CHUNK_FILE\"" "$SUBMIT_FILE_B"
    
    echo "Submitting Job B: $SUBMIT_FILE_B (depends on $JOB_A_ID)"
    sbatch "$SUBMIT_FILE_B"
    
    # sleep for 5 seconds
    sleep 5
    # Optional: Clean up submission script after sbatch
    # rm "$SUBMIT_FILE_A" "$SUBMIT_FILE_B"
done
