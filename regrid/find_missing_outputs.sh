#!/bin/bash
#
# Find input files from a tasklist that have incomplete output
# Updated for remap_dbz_zmid_5min.sh workflow - OPTIMIZED VERSION
#
# Usage: ./find_missing_outputs.sh <tasklist.txt>
#

if [ $# -ne 1 ]; then
    echo "ERROR: Requires exactly 1 argument"
    echo "Usage: $0 <tasklist.txt>"
    exit 1
fi

tasklist="$1"

if [ ! -f "$tasklist" ]; then
    echo "ERROR: Tasklist file not found: $tasklist"
    exit 1
fi

in_dir='/pscratch/sd/w/wcmca1/SCREAMv1-cess2/run_conus'
out_dir='/pscratch/sd/w/wcmca1/SCREAMv1-cess2/remap_conus_5min'
missing_list="${tasklist%.txt}_missing.txt"

echo "Checking for missing output files from tasklist..."
echo "Tasklist: $tasklist"
echo "Output directory: $out_dir"
echo ""

# OPTIMIZATION 1: Pre-build hash set of existing output files
echo "Building index of existing output files..."
declare -A existing_outputs
while IFS= read -r outfile; do
    basename_out=$(basename "$outfile")
    existing_outputs["$basename_out"]=1
done < <(find "$out_dir" -maxdepth 1 -name "*.nc" -type f)
echo "Found ${#existing_outputs[@]} existing output files"
echo ""

# Clear the missing list
> "$missing_list"

# Counter
total_input=0
incomplete_input=0
total_missing=0
expected_outputs_per_file=12

# Read each line from the tasklist
while IFS= read -r line; do
    # Skip empty lines or comments
    [[ -z "$line" || "$line" =~ ^# ]] && continue
    
    # Extract the reflectivity filename from the tasklist line
    # Format: /path/to/script refl_file.nc zmid_file.nc
    refl_file=$(echo "$line" | awk '{print $2}')
    
    # Build full path
    if [[ "$refl_file" =~ ^/ ]]; then
        input_file="$refl_file"
    else
        input_file="${in_dir}/${refl_file}"
    fi
    
    if [ ! -f "$input_file" ]; then
        echo "WARNING: Input file not found: $input_file"
        continue
    fi
    
    total_input=$((total_input + 1))
    filename=$(basename "$input_file")
    
    # OPTIMIZATION 2: Extract date from filename pattern instead of using CDO
    # Pattern: scream.diag_equiv_reflectivity.3hourlyINST.nmonths_x1.2020-05-01-00000.nc
    if [[ "$filename" =~ ([0-9]{4}-[0-9]{2}-[0-9]{2})-([0-9]{5}) ]]; then
        base_date="${BASH_REMATCH[1]}"
        base_time="${BASH_REMATCH[2]}"
    else
        echo "WARNING: Cannot parse date from filename: $filename"
        continue
    fi
    
    # Generate expected timestamps for 3-hourly data (12 timesteps: 00, 03, 06, ..., 33 hours)
    # Each 3-hourly file spans 36 hours with 5-min resolution
    missing_count=0
    
    # For 3-hourly files, we expect outputs at 5-min intervals
    # Simplified: check for expected output pattern
    for hour_offset in {0..33..3}; do
        for min_offset in 0 5 10 15 20 25 30 35 40 45 50 55; do
            # Calculate timestamp
            total_minutes=$((hour_offset * 60 + min_offset))
            hours=$((total_minutes / 60))
            minutes=$((total_minutes % 60))
            
            # Parse base date for day calculation
            if [ $hours -ge 24 ]; then
                days=$((hours / 24))
                hours=$((hours % 24))
                output_date=$(date -d "$base_date + $days days" +%Y-%m-%d 2>/dev/null)
            else
                output_date="$base_date"
            fi
            
            hhmmss=$(printf "%02d%02d00" $hours $minutes)
            timestamp="${output_date}-${hhmmss}"
            
            expected_basename="scream.diag_equiv_reflectivity.5min.INSTANT.nmins_x5.${timestamp}.nc"
            
            # OPTIMIZATION 3: Hash lookup instead of file system check
            if [[ ! -v existing_outputs["$expected_basename"] ]]; then
                missing_count=$((missing_count + 1))
            fi
        done
    done
    
    # If any outputs are missing, add the original tasklist line
    if [ $missing_count -gt 0 ]; then
        echo "$line" >> "$missing_list"
        incomplete_input=$((incomplete_input + 1))
        total_missing=$((total_missing + missing_count))
        echo "Missing $missing_count outputs from: $filename"
    fi
done < "$tasklist"

echo ""
echo "========================================================================"
echo "Summary:"
echo "  Total input files checked: $total_input"
echo "  Input files with missing outputs: $incomplete_input"
echo "  Total missing output files: $total_missing"
echo "  Missing tasklist saved to: $missing_list"
echo "========================================================================"

if [ $incomplete_input -gt 0 ]; then
    echo ""
    echo "To reprocess the missing files, run:"
    echo "  module load taskfarmer"
    echo "  export OMP_NUM_THREADS=1"
    echo "  runcommands.sh $missing_list"
    echo ""
    echo "Or with GNU parallel:"
    echo "  parallel -j 16 < $missing_list"
fi
