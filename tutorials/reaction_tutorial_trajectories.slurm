#!/bin/bash

# ============================================================================
# SLURM RESOURCE REQUEST SECTION
# ============================================================================
# These lines tell SLURM (the job scheduler) what resources you need

#SBATCH --job-name=Oxygen
#SBATCH --partition=medium
#SBATCH --cpus-per-task=36
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=1
# #SBATCH --mem=30000MB
HETEROATOM="Oxygen"

# ============================================================================
# JOB INFORMATION PRINTING
# ============================================================================
# These echo statements help you track what's happening in your job

echo "============================================================================"
echo "Starting Jprogdyn Molecular Dynamics Calculation"
echo "============================================================================"
echo "Job Information:"
echo "  Job ID: $SLURM_JOB_ID"              # Unique ID assigned by SLURM
echo "  Node: $SLURMD_NODENAME"             # Which compute node you're running on
echo "  CPUs allocated: $SLURM_CPUS_PER_TASK"  # How many CPU cores you got
echo "  Memory allocated: ${SLURM_MEM_PER_NODE}M"  # How much RAM you got
echo "  Start time: $(date)"                # When the job started
echo "  Working directory: $(pwd)"          # Where the job is running from
echo ""

# ============================================================================
# CONDA ENVIRONMENT SETUP
# ============================================================================
# This section activates your conda environment where you installed Java/Maven

echo "Setting up conda environment..."
# Source conda initialization script (makes conda command available)
source ~/anaconda3/etc/profile.d/conda.sh

# Activate your specific conda environment (replace 'autode_env' if different)
conda activate Jprogdyn_env

# Verify that Java and Maven are available
echo "  Java and Maven setup:"
echo "  Java version: $(java -version 2>&1 | head -n 1)"
echo "  Java location: $(which java)"
echo "  Maven version: $(mvn -version | head -n 1)"
echo "  Maven location: $(which mvn)"
echo ""

# ============================================================================
# GAUSSIAN ENVIRONMENT SETUP
# ============================================================================
# This sets up Gaussian (needed by Jprogdyn for energy/gradient calculations)

echo "Setting up Gaussian environment..."
# Set the root directory where Gaussian is installed
g16root="/opt"
# Create a unique scratch directory for temporary Gaussian files
# Using $SLURM_JOB_ID makes it unique to this job
GAUSS_SCRDIR="/tmp/$USER/g16Scratch_$SLURM_JOB_ID"
# Export these variables so all programs can see them
export g16root GAUSS_SCRDIR

# Create the scratch directory
mkdir -p $GAUSS_SCRDIR
echo "  Gaussian scratch directory created: $GAUSS_SCRDIR"

# Load Gaussian's configuration
. $g16root/g16/bsd/g16.profile
echo "  Gaussian environment loaded from: $g16root/g16/bsd/g16.profile"
echo ""

# ============================================================================
# PARALLEL PROCESSING SETUP
# ============================================================================
# Control how many threads each program uses

# Set OpenMP threads (used by some computational programs)
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
echo "Threading setup:"
echo "  OMP_NUM_THREADS: $OMP_NUM_THREADS"
echo ""

# ============================================================================
# VERIFY JPROGDYN SETUP
# ============================================================================
# Check that all required files are present before starting the calculation

echo "Verifying Jprogdyn setup..."

# Check if the configuration file exists
CONFIG_FILE="reaction_tutorial_trajectories.config"  # Adjust this to match your actual filename
if [ -f "$CONFIG_FILE" ]; then
    echo "  ✓ Configuration file found: $CONFIG_FILE"
else
    echo "  ✗ ERROR: Configuration file not found: $CONFIG_FILE"
    echo "  Make sure you're in the correct directory with your config file!"
    exit 1
fi

# Check if run_gaussian.sh exists and is executable
GAUSSIAN_SCRIPT="../gaussian/run_gaussian.sh"
if [ -f "$GAUSSIAN_SCRIPT" ]; then
    if [ -x "$GAUSSIAN_SCRIPT" ]; then
        echo "  ✓ run_gaussian.sh found and is executable: $GAUSSIAN_SCRIPT"
    else
        echo "  ⚠ WARNING: run_gaussian.sh found but not executable"
        echo "  Making it executable..."
        chmod +x "$GAUSSIAN_SCRIPT"
    fi
else
    echo "  ✗ ERROR: run_gaussian.sh not found at: $GAUSSIAN_SCRIPT"
    echo "  Check your gaussian_directory path in the config file!"
    exit 1
fi

# Check if frequency file exists
FREQ_FILE="../test_files/dinitro_Cl_F-1H2O-ts-b3lyp_d3bj-631+gd-dmf_pcm.out"
if [ -f "$FREQ_FILE" ]; then
    echo "  ✓ Frequency file found: $FREQ_FILE"
else
    echo "  ✗ ERROR: Frequency file not found: $FREQ_FILE"
    echo "  Check your frequency_file and frequency_directory paths!"
    exit 1
fi

echo ""
# ============================================================================
# MAVEN AND PROJECT STRUCTURE VERIFICATION
# ============================================================================
echo "Verifying Maven and project structure..."

# Check if Maven is available
if ! command -v mvn &> /dev/null; then
    echo "  ✗ ERROR: Maven not found in PATH"
    echo "  Make sure Maven is installed and conda environment is activated"
    exit 1
else
    echo "  ✓ Maven found: $(which mvn)"
fi

# Navigate to the project root (one level up from configs)
echo "Navigating to Jprogdyn project root..."
cd ../  # This takes us from configs/ to Jprog2/

# Verify we're in the right place by checking for pom.xml
if [ -f "pom.xml" ]; then
    echo "  ✓ Found pom.xml in: $(pwd)"
else
    echo "  ✗ ERROR: pom.xml not found after navigating to parent directory"
    echo "  Current directory: $(pwd)"
    echo "  Expected to find pom.xml here"
    exit 1
fi

# Now update the config file path since we changed directories
CONFIG_FULL_PATH="tutorials/${CONFIG_FILE}"
if [ -f "$CONFIG_FULL_PATH" ]; then
    echo "  ✓ Config file accessible at: $CONFIG_FULL_PATH"
else
    echo "  ✗ ERROR: Config file not found at: $CONFIG_FULL_PATH"
    echo "  Looking for: configs/${HETEROATOM}.config"
    exit 1
fi

echo ""

# ============================================================================
# CREATE NECESSARY DIRECTORIES
# ============================================================================
# Jprogdyn needs certain directories to exist

echo "Creating necessary directories..."
mkdir -p checkpoints                        # Where trajectory progress is saved
mkdir -p analysis                        # Where analysis results go
echo "  ✓ Directories created/verified"
echo ""

# ============================================================================
# MAIN CALCULATION
# ============================================================================
# This is where the actual Jprogdyn calculation happens

echo "============================================================================"
echo "Starting Jprogdyn Trajectory Calculation"
echo "============================================================================"
echo "Configuration: $CONFIG_FILE"
echo "Expected runtime: Several hours to days (depends on system size)"
echo "Progress will be saved in checkpoints/ directory every few steps"
echo ""

# Record start time for timing purposes
START_TIME=$(date +%s)

# Run Jprogdyn using Maven
# -Dconfig.filename specifies which config file to use
mvn -e -X exec:java -Dconfig.filename="$CONFIG_FULL_PATH"

# Capture the exit status (0 = success, anything else = failure)
JPROGDYN_EXIT_CODE=$?

# Calculate how long the calculation took
END_TIME=$(date +%s)
RUNTIME=$((END_TIME - START_TIME))
HOURS=$((RUNTIME / 3600))
MINUTES=$(((RUNTIME % 3600) / 60))
SECONDS=$((RUNTIME % 60))

echo ""
echo "============================================================================"
echo "Jprogdyn Calculation Completed"
echo "============================================================================"

# Check if the calculation was successful
if [ $JPROGDYN_EXIT_CODE -eq 0 ]; then
    echo "Status: ✓ SUCCESS"
    echo "All trajectories completed successfully!"
    
    # Count how many checkpoint files were created
    CHECKPOINT_COUNT=$(ls checkpoints/*.chk 2>/dev/null | wc -l)
    echo "Checkpoint files created: $CHECKPOINT_COUNT"
    
else
    echo "Status: ✗ FAILED"
    echo "Jprogdyn exited with error code: $JPROGDYN_EXIT_CODE"
    echo "Check the output above for error messages"
    echo "Common issues:"
    echo "  - Gaussian setup problems"
    echo "  - Memory or disk space issues"
    echo "  - Configuration file errors"
fi

echo "Total runtime: ${HOURS}h ${MINUTES}m ${SECONDS}s"
echo "End time: $(date)"

# ============================================================================
# CLEANUP
# ============================================================================
# Remove temporary files to free up disk space

echo ""
echo "Cleaning up temporary files..."
# Remove the Gaussian scratch directory and all its contents
rm -rf $GAUSS_SCRDIR
echo "  ✓ Gaussian scratch directory cleaned: $GAUSS_SCRDIR"

# Optional: Clean up any other temporary files Maven might have created
# (Usually not necessary, but can help with disk space)
# mvn clean

echo ""
echo "============================================================================"
echo "Job Summary"
echo "============================================================================"
echo "Job completed at: $(date)"
echo "Check the checkpoints/ directory for trajectory results"
echo "Next step: Run analysis phase with job_type : analysis in config file"
echo "============================================================================"
