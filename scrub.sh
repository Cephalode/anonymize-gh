#!/bin/bash

TARGET_DIR="$1"

# Get the absolute path of the directory containing this script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Look for config files in the script's directory, not the current working dir
NAMES_FILE="$SCRIPT_DIR/names.txt"
REPLACEMENT_FILE="$SCRIPT_DIR/new-name.txt"

# Validation
if [ -z "$TARGET_DIR" ]; then
    echo "Usage: ./scrub.sh <directory_path>"
    exit 1
fi

if [ ! -f "$NAMES_FILE" ] || [ ! -f "$REPLACEMENT_FILE" ]; then
    echo "Error: Missing config files."
    echo "Expected at: $NAMES_FILE"
    echo "Expected at: $REPLACEMENT_FILE"
    exit 1
fi

# Read the replacement word (and trim whitespace)
REPLACEMENT_WORD=$(cat "$REPLACEMENT_FILE" | xargs)

if [ -z "$REPLACEMENT_WORD" ]; then
    echo "Error: $REPLACEMENT_FILE is empty."
    exit 1
fi

echo "   [Scrub] Replacement word: '$REPLACEMENT_WORD'"

# Loop through each name in the list
while read -r name; do
    # Skip empty lines
    if [ -n "$name" ]; then
        # Find files containing the name and replace
        # We use || true to prevent the script from exiting if grep finds nothing
        grep -rIl "$name" "$TARGET_DIR" | xargs -I {} perl -pi -e "s/\Q$name\E/$REPLACEMENT_WORD/ig" "{}" || true
    fi
done < "$NAMES_FILE"

echo "   [Scrub] Cleanup complete."
