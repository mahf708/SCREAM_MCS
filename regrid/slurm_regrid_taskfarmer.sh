#!/bin/bash
#SBATCH -A e3sm
#SBATCH -N 8              # 4 nodes: 1 for server, 3 for workers
#SBATCH -c 128            # All cores available
#SBATCH --exclusive       # Exclusive node access
#SBATCH -q regular        # Use regular queue for large task lists
#SBATCH -t 00:30:00       # 30 mins
#SBATCH -C cpu
#SBATCH --job-name=regrid
#SBATCH --mail-user=mahf708@nersc.gov
#SBATCH --mail-type=ALL
#SBATCH --output=logs/log_remap_dbz_zmid.%j

# move to /pscratch/sd/m/mahf708/SCREAM_MCS/regrid
cd /pscratch/sd/m/mahf708/SCREAM_MCS/regrid
export BASE_DIR=/pscratch/sd/m/mahf708/SCREAM_MCS/regrid

# Create logs directory if it doesn't exist
mkdir -p logs

# Set number of parallel tasks in each node
export THREADS=4

# Load taskfarmer module
module load taskfarmer

# The TASKLIST variable is injected by the launch script
# E.g., TASKLIST="split_tasks/tasklist_chunk_00.txt"
if [ -z "$TASKLIST" ]; then
    echo "ERROR: TASKLIST variable not set."
    exit 1
fi

# 0. Remove stuff like progress and done
# actual files look like: progress.tasklist_chunk_03_missing.txt
# Remove "split_tasks/" prefix AND ".txt" suffix from TASKLIST
TASK_BASE=$(basename "${TASKLIST}" .txt)
echo "trying to remove progress.${TASK_BASE}* and done.${TASK_BASE}*"
rm "progress.${TASK_BASE}"*
rm "done.${TASK_BASE}"*
rm "fastrecovery.${TASK_BASE}"*

# 1. Use find_missing_outputs.sh to see what actually needs to be run
# This generates ${TASKLIST%.txt}_missing.txt
echo "Identifying missing tasks for $TASKLIST..."
./find_missing_outputs.sh "$TASKLIST"

MISSING_TASKLIST="${TASKLIST%.txt}_missing.txt"

if [ ! -s "$MISSING_TASKLIST" ]; then
    echo "All tasks in $TASKLIST are already processed! Exiting early."
    exit 0
fi

echo "Running taskfarmer with $(wc -l < "$MISSING_TASKLIST") tasks..."
runcommands.sh "$MISSING_TASKLIST"

echo "End time: $(date)"
