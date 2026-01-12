#!/bin/bash

set -e

SUFFIX="-ancient"
WORK_DIR="repo_workspace"
CURRENT_DIR="$(pwd)"

mkdir -p "$WORK_DIR"

echo "Identifying user..."
USERNAME=$(gh api user --jq '.login')
if [ -z "$USERNAME" ]; then
    echo "Error: gh not authenticated"
    exit 1
fi
echo "Authenticated as: $USERNAME"

echo "Fetching archived repositories..."
repos=$(gh repo list \
    --limit 1000 \
    --source \
    --json name,isArchived \
    --jq '.[] | select(.isArchived == true) | .name')

for repo in $repos; do
    if [[ "$repo" != *"$SUFFIX" ]]; then
        continue
    fi

    base_name="${repo%$SUFFIX}"
    TARGET_DIR="$WORK_DIR/$base_name"

    echo "------------------------------------------------"
    echo "Processing ancient repo: $repo"

    # Check if non-ancient repo already exists
    if gh repo view "$USERNAME/$base_name" >/dev/null 2>&1; then
        echo "Repo '$base_name' already exists. Skipping."
        continue
    fi

    echo "No matching repo found. Restoring '$base_name' from '$repo'."

    # Clean workspace
    rm -rf "$TARGET_DIR"

    # Clone ancient repo
    gh repo clone "$USERNAME/$repo" "$TARGET_DIR" -- -q

    cd "$TARGET_DIR" || exit

    # Remove history
    rm -rf .git

    # Reinitialize
    git init -b main
    git add .
    git commit -m "Restore from $repo"

    # Create new repo
    gh repo create "$base_name" --private --source=. --remote=origin

    # Push files
    git push -u origin main

    cd "$CURRENT_DIR" || exit

    echo "Restored '$base_name' ✅"
done

echo "All ancient repos processed."
