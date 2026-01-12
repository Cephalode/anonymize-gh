#!/bin/bash

WORKSPACE="repo_workspace"
SCRUBBER="./scrub.sh"

# Pre-flight check
if [ ! -x "$SCRUBBER" ]; then
    echo "Error: $SCRUBBER not found or not executable. Did you 'chmod +x' it?"
    exit 1
fi

mkdir -p "$WORKSPACE"

echo "Fetching repo list... hope your internet is faster than a 3D print on onycho."

# Fetch repos. Limit is 1000; if you have more, we need to discuss data hoarding.
# We pipe directly to the loop to avoid massive variable expansion.
gh repo list --limit 1000 --no-archived --json sshUrl,name --jq '.[] | .sshUrl + " " + .name' | while read -r url name; do
    TARGET_DIR="$WORKSPACE/$name"

    echo "---------------------------------------------------"
    if [ -d "$TARGET_DIR" ]; then
        echo "[$name] Directory exists. Skipping clone (pulling might be safer manually)."
    else
        echo "[$name] Cloning..."
        git clone "$url" "$TARGET_DIR" --quiet
    fi

    # The Scrubbing
    "$SCRUBBER" "$TARGET_DIR"
done

echo "---------------------------------------------------"
echo "All done. Your code is now chemically balanced."
