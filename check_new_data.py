import os
import json
import shutil
from collections import defaultdict

# Directory containing the datasets
base_dir = os.path.join(os.path.dirname(__file__), "teleoperation_dataset")
# Directory to copy files to
target_base = os.path.join(os.path.dirname(__file__), "gello_pd_dataset_a")

success_counts = defaultdict(int)
total_counts = defaultdict(int)

for root, dirs, files in os.walk(base_dir):
    task = os.path.relpath(root, base_dir)
    for fname in files:
        if "cpu" in fname and fname.endswith(".json"):
            fpath = os.path.join(root, fname)
            # Copy .json file
            rel_dir = os.path.relpath(root, base_dir)
            target_dir = os.path.join(target_base, rel_dir)
            os.makedirs(target_dir, exist_ok=True)
            shutil.copy2(fpath, os.path.join(target_dir, fname))
            # Copy corresponding .h5 file
            h5_name = fname[:-5] + ".h5"
            h5_path = os.path.join(root, h5_name)
            if os.path.exists(h5_path):
                shutil.copy2(h5_path, os.path.join(target_dir, h5_name))
            else:
                print(f"Warning: {h5_path} not found")
            # Count success in episodes
            try:
                with open(fpath, "r") as f:
                    data = json.load(f)
                episodes = data.get("episodes", [])
                total_counts[task] += len(episodes)
                for ep in episodes:
                    if ep.get("success"):
                        success_counts[task] += 1
            except Exception as e:
                print(f"Error reading {fpath}: {e}")

print("Task Success Summary:")
for task in sorted(total_counts):
    print(f"Task: {task}")
    # print(f"  Total: {total_counts[task]}")
    print(f"  Success: {success_counts[task]}")
    # print(
    #     f"  Success Rate: {success_counts[task] / total_counts[task]:.2%}\n"
    #     if total_counts[task]
    #     else "  No data\n"
    # )
