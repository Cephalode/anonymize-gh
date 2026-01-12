#!/bin/bash

# Configuration
NAMES_FILE="names.txt"
REPLACEMENT_FILE="new-name.txt"
SUFFIX="-ancient"
WORK_DIR="repo_workspace"
CURRENT_DIR=$(pwd)

# Check requirements
if [ ! -f "$NAMES_FILE" ]; then
    echo "Error: $NAMES_FILE not found."
    exit 1
fi
if [ ! -f "$REPLACEMENT_FILE" ]; then
    echo "Error: $REPLACEMENT_FILE not found."
    exit 1
fi
if [ ! -f "./scrub.sh" ]; then
    echo "Error: scrub.sh script not found."
    exit 1
fi

chmod +x scrub.sh
mkdir -p "$WORK_DIR"

echo "Identifying user..."
USERNAME=$(gh api user --jq '.login')
if [ -z "$USERNAME" ]; then
    echo "Could not identify GitHub user."
    exit 1
fi
echo "Authenticated as: $USERNAME"

echo "Fetching ALL repositories..."
repos=$(gh repo list --limit 1000 --source --json name,isArchived --jq '.[] | "\(.name)\t\(.isArchived)"')

echo "$repos" | while IFS=$'\t' read -r repo is_archived; do
    [ -z "$repo" ] && continue

    echo "------------------------------------------------"
    echo "Processing: $repo (Archived: $is_archived)"
    TARGET_DIR="$WORK_DIR/$repo"

    # Skip if this IS an archive repo
    if [[ "$repo" == *"$SUFFIX" ]]; then
        echo "Skipping $repo (already has suffix)."
        continue
    fi

    # Clean workspace
    if [ -d "$TARGET_DIR" ]; then
        rm -rf "$TARGET_DIR"
    fi
    
    # Clone
    gh repo clone "$USERNAME/$repo" "$TARGET_DIR" -- -q

    echo "Scanning..."
    if rg -q -i -f "$NAMES_FILE" "$TARGET_DIR"; then
        echo "MATCH FOUND in $repo! Sanitizing."

        new_name="${repo}${SUFFIX}"
        REMOTE_RENAMED=false

        # Check if the archive name already exists
        if gh repo view "$USERNAME/$new_name" >/dev/null 2>&1; then
            echo "WARNING: Archive repo '$new_name' already exists."
            echo "Skipping rename/archive steps. Will overwrite '$repo' with sanitized history."
            REMOTE_RENAMED=false
        else
            # Proceed with Rename & Archive flow
            if [ "$is_archived" == "true" ]; then
                echo "Unarchiving repo to allow rename..."
                gh repo unarchive "$USERNAME/$repo" --yes
            fi

            echo "Renaming remote repo to $new_name..."
            if gh repo rename "$new_name" --repo "$USERNAME/$repo" --yes; then
                
                echo "Archiving old repo..."
                gh repo edit "$USERNAME/$new_name" \
                    --visibility private \
                    --accept-visibility-change-consequences \
                    --enable-issues=false \
                    --enable-wiki=false
                gh repo archive "$USERNAME/$new_name" --yes
                
                REMOTE_RENAMED=true
            else
                echo "Rename failed unexpectedly. Skipping this repo to be safe."
                continue
            fi
        fi

        # --- LOCAL CLEANUP & SCRUB ---
        echo "Processing local files..."
        cd "$TARGET_DIR" || exit
        
        # 1. Delete history
        rm -rf .git
        
        # 2. Run Scrubber
        "$CURRENT_DIR/scrub.sh" "$CURRENT_DIR/$TARGET_DIR"

        # 3. Init new git history
        git init -b main
        git add .
        git commit -m "Initial commit"

        # --- REMOTE RESTORATION ---
        if [ "$REMOTE_RENAMED" = true ]; then
            # Case A: We successfully renamed the old one. Create a fresh new one.
            echo "Creating new remote repo: $repo"
            gh repo create "$repo" --private --source=. --remote=origin
            git push -u origin main
        else
            # Case B: The old one still exists (because archive name collided).
            # We must force push the new clean history to the EXISTING repo.
            echo "Overwriting existing remote '$repo' with clean history..."
            
            # Ensure remote is set (git init wiped it)
            git remote add origin "https://github.com/$USERNAME/$repo.git"
            
            # Force push is required because histories don't match
            git push -u -f origin main
        fi
        
        echo "Done with $repo."
        cd "$CURRENT_DIR" || exit

    else
        echo "Clean. Removing local clone."
        rm -rf "$TARGET_DIR"
    fi
done

echo "All tasks complete."
