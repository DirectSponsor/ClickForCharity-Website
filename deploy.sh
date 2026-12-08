#!/bin/bash

# ClickForCharity Deployment Script
# Safe deployment with data separation and pre-deploy backups

set -e  # Exit on any error

# Configuration
REMOTE_HOST="clickforcharity"
REMOTE_PATH="/var/www/clickforcharity.net/public_html"
LOCAL_PATH="$(pwd)"
REMOTE_BACKUP_DIR="/root/backups/clickforcharity-deploys"

# Non-interactive mode: -y / --auto / DEPLOY_AUTO=1 skips prompts (not deletions)
# (agent/CI use). Humans still get the prompts.
AUTO_MODE=false
for arg in "$@"; do
    case "$arg" in -y|--auto|auto) AUTO_MODE=true ;; esac
done
[[ "${DEPLOY_AUTO:-0}" == "1" ]] && AUTO_MODE=true

# Prompt helper - AUTO_MODE returns true without reading stdin.
# All remote commands get </dev/null so they can't consume piped stdin.
confirm() {
    local prompt="$1"
    if $AUTO_MODE; then
        echo "$prompt y (auto)"
        return 0
    fi
    read -rp "$prompt" -n 1
    echo
    [[ $REPLY =~ ^[Yy]$ ]]
}

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging function
log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

success() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] ✅ $1${NC}"
}

warning() {
    echo -e "${YELLOW}[$(date +'%Y-%m-%d %H:%M:%S')] ⚠️  $1${NC}"
}

error() {
    echo -e "${RED}[$(date +'%Y-%m-%d %H:%M:%S')] ❌ $1${NC}"
    exit 1
}

# Auto-commit pending changes to prevent backlog
auto_commit_changes() {
    log "Checking for pending changes..."
    
    # Check if we have any changes to commit
    if [[ -n $(git status --porcelain) ]]; then
        local change_count=$(git status --porcelain | wc -l)
        log "Found $change_count pending changes"
        
        # Ask for custom commit message
        echo ""
        if $AUTO_MODE; then
            custom_msg=""
        else
            read -p "Enter commit message (or press Enter for auto-generated): " -r custom_msg
            echo ""
        fi
        
        # Add all changes including deletions
        git add -A
        
        # Use custom message or create default
        if [[ -n "$custom_msg" ]]; then
            local commit_msg="$custom_msg"
        else
            local commit_msg="Auto-commit before deployment - $(date +'%Y-%m-%d %H:%M:%S')"
        fi
        
        # Commit the changes
        git commit -m "$commit_msg"
        
        success "Committed $change_count changes with message: $commit_msg"
        
        # Push to GitHub
        log "Pushing to GitHub..."
        if git push origin main; then
            success "Pushed to GitHub successfully"
        else
            warning "Failed to push to GitHub (continuing with deployment)"
        fi
    else
        log "No pending changes to commit"
    fi
}

# Pre-deployment checks
pre_deploy_checks() {
    log "Running pre-deployment checks..."
    
    # Check if we're in the CFC directory
    if [[ ! -d "site" ]] || [[ ! -f "site/index.html" ]] || [[ ! -d "site/api" ]]; then
        error "Not in ClickForCharity directory. Missing site/, site/index.html or site/api/"
    fi
    
    # Check server connectivity
    if ! ssh "$REMOTE_HOST" </dev/null "echo 'Connection test'" >/dev/null 2>&1; then
        error "Cannot connect to $REMOTE_HOST"
    fi
    
    success "Pre-deployment checks passed"
}

# Snapshot the actual live webroot, including server-only analytics, before --delete.
create_remote_backup() {
    log "Backing up live webroot outside the webroot..."

    ssh "$REMOTE_HOST" </dev/null "
        set -e
        umask 077
        backup_dir='$REMOTE_BACKUP_DIR'
        mkdir -p \"\$backup_dir\"
        chmod 700 \"\$backup_dir\"
        backup_file=\$(mktemp --suffix=.tar.gz \"\$backup_dir/webroot-\$(date +%Y%m%d-%H%M%S)-XXXXXX\")
        trap 'rm -f \"\$backup_file\"' EXIT
        tar -czf \"\$backup_file\" -C '$(dirname "$REMOTE_PATH")' '$(basename "$REMOTE_PATH")'
        tar -tzf \"\$backup_file\" >/dev/null
        tar -tf \"\$backup_file\" public_html/index.html public_html/thank-you/index.html public_html/data/analytics/ >/dev/null
        trap - EXIT
        echo \"Backup verified: \$backup_file\"
    "
}

# Safety check: preview deletions before they happen
preview_deletions() {
    log "Checking for files that would be DELETED on server..."
    
    local preview deletions
    if ! preview=$(rsync -avzn --delete --itemize-changes \
        --exclude='.git/' \
        --exclude='node_modules/' \
        --exclude='*.tmp' \
        --exclude='*.log' \
        --exclude='deploy.sh' \
        --exclude='.DS_Store' \
        --exclude='Thumbs.db' \
        --exclude='site/' \
        --exclude='data/analytics/' \
        "$LOCAL_PATH/site/" "$REMOTE_HOST:$REMOTE_PATH/" </dev/null); then
        error "Dry run failed; refusing to deploy."
    fi
    printf '%s\n' "$preview"
    deletions=$(printf '%s\n' "$preview" | grep '^\*deleting' || true)
    
    if [[ -n "$deletions" ]]; then
        warning "⚠️  The following files will be DELETED from the server:"
        echo "$deletions" | sed 's/^\*deleting   /  - /'
        echo ""
        if $AUTO_MODE; then
            error "Refusing to auto-approve deletions."
        fi
        if ! confirm "Continue with these deletions? (y/N): "; then
            error "Deployment cancelled to prevent deletions."
        fi
    else
        success "No files will be deleted."
    fi
}

# Deploy files to remote server
deploy_files() {
    log "Deploying files to $REMOTE_HOST:$REMOTE_PATH..."
    
    rsync -avz --delete \
        --exclude='.git/' \
        --exclude='node_modules/' \
        --exclude='*.tmp' \
        --exclude='*.log' \
        --exclude='deploy.sh' \
        --exclude='.DS_Store' \
        --exclude='Thumbs.db' \
        --exclude='site/' \
        --exclude='data/analytics/' \
        --progress \
        "$LOCAL_PATH/site/" "$REMOTE_HOST:$REMOTE_PATH/" </dev/null

    
    success "Files deployed successfully"
}

# Fix permissions on remote server
fix_permissions() {
    log "Fixing file permissions on remote server..."
    
    ssh "$REMOTE_HOST" </dev/null "
        sudo chown -R www-data:www-data '$REMOTE_PATH'
        find '$REMOTE_PATH' -type d -exec chmod 755 {} \;
        find '$REMOTE_PATH' -type f -exec chmod 644 {} \;
        echo 'Permissions fixed'
    "
    
    success "Permissions updated"
}

# Keep the two newest verified live-site snapshots, but never delete one without
# showing the exact paths and receiving a separate confirmation.
prune_remote_backups() {
    local old file kept
    old=$(ssh "$REMOTE_HOST" </dev/null \
        "set -o pipefail; find '$REMOTE_BACKUP_DIR' -maxdepth 1 -type f -name 'webroot-*.tar.gz' -printf '%f\n' | sort -r | tail -n +3") ||
        error "Could not list server backups; no archives removed."
    [[ -n "$old" ]] || return 0

    kept=$(ssh "$REMOTE_HOST" </dev/null \
        "set -o pipefail; find '$REMOTE_BACKUP_DIR' -maxdepth 1 -type f -name 'webroot-*.tar.gz' -printf '%f\n' | sort -r | awk 'NR <= 2'") ||
        error "Could not list the two newest backups; no archives removed."
    while IFS= read -r file; do
        [[ "$file" =~ ^webroot-[0-9]{8}-[0-9]{6}-[a-zA-Z0-9]{6}\.tar\.gz$ ]] ||
            error "Unexpected backup filename; refusing to prune."
        ssh "$REMOTE_HOST" </dev/null \
            "tar -tzf '$REMOTE_BACKUP_DIR/$file' >/dev/null && tar -tf '$REMOTE_BACKUP_DIR/$file' public_html/index.html >/dev/null" ||
            error "A retained backup failed verification; no archives removed."
    done <<< "$kept"

    echo "Older webroot archives eligible for removal:"
    while IFS= read -r file; do
        [[ "$file" =~ ^webroot-[0-9]{8}-[0-9]{6}-[a-zA-Z0-9]{6}\.tar\.gz$ ]] ||
            error "Unexpected backup filename; refusing to prune."
        echo "  $REMOTE_HOST:$REMOTE_BACKUP_DIR/$file"
    done <<< "$old"

    if $AUTO_MODE; then
        warning "Automatic mode leaves older archives untouched; prune with explicit confirmation."
        return 0
    fi
    if ! confirm "Delete exactly these older archives? (y/N): "; then
        warning "Older archives retained."
        return 0
    fi

    while IFS= read -r file; do
        ssh "$REMOTE_HOST" </dev/null "rm -- '$REMOTE_BACKUP_DIR/$file'"
    done <<< "$old"
    success "Older webroot archives removed."
}

verify_site() {
    local path
    for path in / /thank-you/ /thank-you/fonts/inter-latin.woff2 /thank-you/fonts/kavoon-latin.woff2; do
        curl -fsSL --retry 2 --max-time 15 -o /dev/null "https://clickforcharity.net$path" ||
            error "Live check failed for $path; backups left untouched."
    done
    success "Homepage, thank-you page and both fonts respond successfully."
}

# Main deployment process
main() {
    log "🚀 Starting ClickForCharity deployment..."
    echo "Local: $LOCAL_PATH"
    echo "Remote: $REMOTE_HOST:$REMOTE_PATH"
    echo ""
    
    # Warn if changelog hasn't been updated since last commit
    if git diff --quiet HEAD -- site/changelog.html 2>/dev/null; then
        echo ""
        echo "⚠️  site/changelog.html hasn't changed since the last commit."
        echo "   If you made significant changes, run first: ./add-changelog.sh \"Category\" \"Description\""
        echo "   (deploying anyway — this is just a reminder)"
        echo ""
    fi

    # Ask for confirmation
    if ! confirm "Continue with deployment? (y/N): "; then
        log "Deployment cancelled"
        exit 0
    fi
    
    auto_commit_changes
    pre_deploy_checks
    preview_deletions
    create_remote_backup
    deploy_files
    fix_permissions
    verify_site
    prune_remote_backups
    
    success "🎉 Deployment completed successfully!"
    log "Site: https://clickforcharity.net/"
}

# Run main function
main "$@"
