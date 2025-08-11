#!/bin/bash

# Define all tasks to be evaluated
TASKS=(
  # "Tabletop-Find-Cube-RedDown-v1"
  # "Tabletop-Find-Cube-WithPivot-v1"
  # "Tabletop-Find-Dice-v1"
  # "Tabletop-Move-Balls-WithDustpan-v1"
  # "Tabletop-Move-Cube-WithPivot-v1"
  # "Tabletop-Open-Cabinet-WithSwitch-v1"
  # "Tabletop-Pick-Cylinder-WithObstacle-v1"
  # "Tabletop-Pick-Eraser-FromHolder-v1"
  # "Tabletop-Rotate-Cube-Twice-v1"
  "Tabletop-Stack-Cube-WithColor-v1"
)

# Check if a name was provided
if [ -z "$1" ]; then
  echo "Error: Please provide a person's name as an argument."
  echo "Usage: ./evaluate_for_human.sh <name>"
  exit 1
fi

# Create directory for the person's evaluation
PERSON_NAME="$1"
EVAL_DIR="/home/lr-2002/project/reasoning_manipulation/gello_software/human_eval/${PERSON_NAME}"
mkdir -p "$EVAL_DIR"
echo "Created evaluation directory for $PERSON_NAME at $EVAL_DIR"

# Capture Ctrl+C signal, terminate all child processes and descendants
trap 'echo "Killing all child processes..."; kill -- -$$ 2>/dev/null; exit' SIGINT

# Initialize robot (commented out as it requires dynamixel_sdk which might not be installed)
# Uncomment the following lines if you have the required hardware and SDK installed
python scripts/gello_get_offset.py \
  --start-joints 0 0.3925 0 -1.9625 0 2.355 1.57 \
  --joint-signs 1 1 1 1 1 -1 1 \
  --port /dev/serial/by-id/usb-FTDI_USB__-__Serial_Converter_FTA7NP9G-if00-port0

# Log that we're skipping hardware initialization
echo "Skipping hardware initialization - running in simulation mode only"

run_experiments() {
  # Use script and stdbuf for line buffering and pseudo-terminal allocation to ensure real-time output
  script -q -c "stdbuf -oL python experiments/launch_ms.py --robot sim_panda --record --env-name Tabletop-Open-Drawer-v1 " /dev/null &
  PID1=$!
  script -q -c "stdbuf -oL python experiments/run_env.py --agent=gello" /dev/null &
  PID2=$!

  # Output PIDs for main loop to capture
  echo "$PID1 $PID2" >run_experiments.pids

  # Wait for all background processes to complete
  wait
}

# Set maximum runs to 2 for each task
MAX_RUNS=2

# Iterate through all tasks
for TASK in "${TASKS[@]}"; do
  echo -e "\n========================================"
  echo "Starting evaluation for task: $TASK"
  echo -e "========================================\n"

  # Create task directory
  TASK_DIR="$EVAL_DIR/${TASK}"
  mkdir -p "$TASK_DIR"
  echo "Created task directory: $TASK_DIR"

  COUNT=0
  while [ $COUNT -lt $MAX_RUNS ]; do
    COUNT=$((COUNT + 1))
    echo "Run $COUNT of $MAX_RUNS for task $TASK"

    # Create timestamp for this run
    TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
    RUN_DIR="$TASK_DIR/run_${TIMESTAMP}"
    mkdir -p "$RUN_DIR"
    echo "Created run directory: $RUN_DIR"

    FIFO=$(mktemp -u)
    mkfifo "$FIFO"

    # Start both processes, redirecting their output to the FIFO
    # Create a log file in the run directory
    LOG_FILE="$RUN_DIR/run_log.txt"
    touch "$LOG_FILE"
    echo "Starting task: $TASK at $(date)" >"$LOG_FILE"

    # Run the processes with recording enabled to capture the output
    script -q -c "stdbuf -oL python experiments/launch_ms.py --robot sim_panda --env-name $TASK --record --output_dir /ssd/gello_software/human_eval/$PERSON_NAME/$TASK/run_$TIMESTAMP" /dev/null >"$FIFO" 2>&1 &
    PID1=$!
    script -q -c "stdbuf -oL python experiments/run_env.py --agent=gello" /dev/null >"$FIFO" 2>&1 &
    PID2=$!

    # Store the PIDs in the run directory for reference
    echo "$PID1 $PID2" >"$RUN_DIR/process_pids.txt"

    DETECTED=0

    # Read the output line-by-line in real time
    while IFS= read -r line; do
      echo "$line"
      if [[ "$line" == *"Video saved"* || "$line" == *"Task finished"* ]]; then
        DETECTED=1
        echo "Detected 'Video saved' or 'Task finished', killing experiment processes, sleeping 2 seconds and continuing..."
        kill "$PID1" 2>/dev/null
        kill "$PID2" 2>/dev/null
        break
      fi
    done <"$FIFO"

    # Clean up
    rm "$FIFO"
    wait "$PID1" 2>/dev/null
    wait "$PID2" 2>/dev/null

    if [ $DETECTED -eq 0 ]; then
      echo "No completion detected for task $TASK run $COUNT. Skipping to next run."
    fi

    # Short pause between runs
    sleep 2
  done

  echo "Completed $MAX_RUNS runs for task $TASK"
done

echo -e "\n========================================"
echo "Evaluation for $PERSON_NAME completed. Results stored in $EVAL_DIR"
echo -e "========================================\n"
