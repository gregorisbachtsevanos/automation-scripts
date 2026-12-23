
#!/bin/bash

PROJECTS_DIR="."

for repo in "$PROJECTS_DIR"/*; do
  if [ ! -d "$repo" ]; then
    continue
  fi

  REPO_NAME=$(basename "$repo")

  echo ""
  echo "======================================"
  echo "Processing: $REPO_NAME"
  echo "======================================"

  # Enter repository directory
  pushd "$repo" > /dev/null || continue

  # Check if it's a git repo
  if [ ! -d ".git" ]; then
    echo "[$REPO_NAME] Skipping: not a git repository"
    popd > /dev/null
    continue
  fi

  # Get current branch
  CURRENT_BRANCH=$(git branch --show-current)

  # Check for uncommitted changes
  if [ -n "$(git status --porcelain)" ]; then
    echo "[$REPO_NAME] WARNING: Uncommitted changes found!"
    echo "[$REPO_NAME] Skipping repository to protect local changes."
    popd > /dev/null
    continue
  fi

  # Fetch latest remote information
  echo "[$REPO_NAME] Fetching remote changes..."

  if ! git fetch origin; then
    echo "[$REPO_NAME] Fetch failed. Skipping repository."
    popd > /dev/null
    continue
  fi

  # Check for unpushed commits
  UPSTREAM=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)

  if [ -n "$UPSTREAM" ]; then
    UNPUSHED=$(git log "$UPSTREAM"..HEAD --oneline)

    if [ -n "$UNPUSHED" ]; then
      echo "[$REPO_NAME] WARNING: Unpushed commits found!"
      echo "$UNPUSHED"
      echo "[$REPO_NAME] Skipping repository."
      popd > /dev/null
      continue
    fi
  else
    echo "[$REPO_NAME] WARNING: No upstream configured for $CURRENT_BRANCH."
    echo "[$REPO_NAME] Skipping repository to be safe."
    popd > /dev/null
    continue
  fi

  # Detect package manager
  LOCKFILES=()

  [ -f "yarn.lock" ] && LOCKFILES+=("yarn")
  [ -f "package-lock.json" ] && LOCKFILES+=("npm")
  [ -f "pnpm-lock.yaml" ] && LOCKFILES+=("pnpm")

  if [ ${#LOCKFILES[@]} -eq 0 ]; then
    echo "[$REPO_NAME] WARNING: No recognized lockfile found."
    echo "[$REPO_NAME] Skipping repository."
    popd > /dev/null
    continue
  fi

  if [ ${#LOCKFILES[@]} -gt 1 ]; then
    echo "[$REPO_NAME] WARNING: Multiple lockfiles found: ${LOCKFILES[*]}"
    echo "[$REPO_NAME] Skipping repository."
    popd > /dev/null
    continue
  fi

  PACKAGE_MANAGER="${LOCKFILES[0]}"

  echo "[$REPO_NAME] Detected package manager: $PACKAGE_MANAGER"

  # Checkout develop if needed
  if [ "$CURRENT_BRANCH" != "develop" ]; then
    echo "[$REPO_NAME] Switching to develop..."

    if ! git checkout develop; then
      echo "[$REPO_NAME] Failed to checkout develop. Skipping."
      popd > /dev/null
      continue
    fi
  else
    echo "[$REPO_NAME] Already on develop"
  fi

  # Pull latest changes
  echo "[$REPO_NAME] Pulling develop..."

  if ! git pull --ff-only origin develop; then
    echo "[$REPO_NAME] Pull failed. Skipping installation."
    popd > /dev/null
    continue
  fi

  # Install dependencies
  echo "[$REPO_NAME] Installing dependencies using $PACKAGE_MANAGER..."

  case "$PACKAGE_MANAGER" in
    yarn)
      yarn install --frozen-lockfile
      ;;
    npm)
      npm ci
      ;;
    pnpm)
      pnpm install --frozen-lockfile
      ;;
  esac

  if [ $? -ne 0 ]; then
    echo "[$REPO_NAME] ERROR: Dependency installation failed!"
  else
    echo "[$REPO_NAME] Successfully updated!"
  fi

  popd > /dev/null

done

echo ""
echo "======================================"
echo "All repositories processed."
echo "======================================"
