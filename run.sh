#!/bin/bash

# 捕获 Ctrl+C 信号，终止所有子进程和子孙进程
trap 'echo "Killing all child processes..."; kill -- -$$ 2>/dev/null; exit' SIGINT
python scripts/gello_get_offset.py \
  --start-joints 0 0.3925 0 -1.9625 0 2.355 0. \
  --joint-signs 1 1 1 1 1 -1 1 \
  --port /dev/serial/by-id/usb-FTDI_USB__-__Serial_Converter_FTA7NP9G-if00-port0

run_experiments() {
  # 使用 script 和 stdbuf 强制行缓冲并分配伪终端，确保输出实时刷新
  script -q -c "stdbuf -oL python experiments/launch_ms.py --robot sim_panda --record --env-name Tabletop-Open-Drawer-v1" /dev/null &
  PID1=$!
  script -q -c "stdbuf -oL python experiments/run_env.py --agent=gello" /dev/null &
  PID2=$!

  # 输出两个PID，便于主循环捕获
  echo "$PID1 $PID2" >run_experiments.pids

  # 等待所有后台进程完成
  wait
}

MAX_RUNS=10
COUNT=0
while true; do
  echo $COUNT
  FIFO=$(mktemp -u)
  mkfifo "$FIFO"
  # Start both processes, redirecting their output to the FIFO
  script -q -c "stdbuf -oL python experiments/launch_ms.py --robot sim_panda  --env-name Tabletop-Open-Door-WithCabinet-OD-v1" /dev/null >"$FIFO" 2>&1 &
  PID1=$!
  script -q -c "stdbuf -oL python experiments/run_env.py --agent=gello" /dev/null >"$FIFO" 2>&1 &
  PID2=$!

  DETECTED=0
  COUNT=$((COUNT + 1))
  # Read the output line-by-line in real time
  while IFS= read -r line; do
    echo "$line"
    if [[ "$line" == *"Video saved"* || "$line" == *"Task finished"* ]]; then
      DETECTED=1
      echo "Detected 'Video saved' or 'Task finished', killing experiment processes, sleeping 2 seconds and rerunning..."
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
    break
  fi

  if [ $COUNT -ge $MAX_RUNS ]; then
    echo "Reached max runs ($MAX_RUNS), exiting."
    break
  fi
done
