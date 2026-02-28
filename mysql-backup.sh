#!/bin/bash
##################################
#
# MySQL Backup Script (Consolidated)
#
# Installation:
# 0. Place this script in /usr/local/sbin with 700 rights (chmod 700)
# 1. Create a user in MySQL with SELECT, RELOAD and LOCK TABLES on all databases
# 2. Configure the settings below as needed
# 3. Create the backup directory (e.g., /var/myexport)
# 4. Schedule with cron to run periodically (e.g., 3 times a day)
#
# Usage:
#   ./mysql-backup.sh                    # Backup all databases individually
#   ./mysql-backup.sh db1 db2            # Backup specific databases
#   ./mysql-backup.sh --all-databases    # Backup all databases in one file
#
##################################

# Configuration
USER="${MYSQL_USER:-root}"
PASS="${MYSQL_ROOT_PASSWORD:-}"
COPIES=2
BASE="${BACKUP_PATH:-/var/myexport}"
MODE="individual"  # "individual" or "all-databases"

# Parse command line arguments
if [ "$1" == "--all-databases" ]; then
    MODE="all-databases"
    shift
fi

# Check if backup directory exists
if [ ! -d "$BASE" ]; then
    echo "Error: Backup directory $BASE not available"
    echo "Please create the directory or set BACKUP_PATH environment variable"
    exit 1
fi

# Build password argument
if [ -n "$PASS" ]; then
    PASS_ARG="--password=$PASS"
else
    PASS_ARG=""
fi

echo
echo "==================================="
echo "MySQL Backup Script"
echo "Date: $(date)"
echo "Mode: $MODE"
echo "Base: $BASE"
echo "Copies to keep: $COPIES"
echo "==================================="
echo

# Rotate backup function
rotate_backups() {
    local filename="$1"
    local i=$(($COPIES - 1))
    while [ $i -ge 0 ]; do
        if [ -s "$BASE/$filename.$i.gz" ]; then
            mv "$BASE/$filename.$i.gz" "$BASE/$filename.$(($i+1)).gz"
        fi
        i=$(($i-1))
    done
}

# Backup all databases in one file
if [ "$MODE" == "all-databases" ]; then
    echo "Dumping all databases into single file..."
    rotate_backups "databases.sql"
    if /usr/bin/mysqldump -u "$USER" $PASS_ARG --all-databases | gzip > "$BASE/databases.sql.0.gz"; then
        echo "✓ All databases backed up successfully"
    else
        echo "✗ Failed to backup databases"
        exit 1
    fi
else
    # Determine which databases to backup
    if [ $# -gt 0 ]; then
        DBLIST="$*"
        echo "Backing up specified databases: $DBLIST"
    else
        echo "Discovering databases..."
        DBLIST=$(mysql -u "$USER" $PASS_ARG -s -e 'show databases')
    fi

    # Backup each database individually
    for N in $DBLIST; do
        case $N in
            "Database")
                # Skip header from mysql output
                ;;
            "information_schema")
                echo "⊘ Skipping information_schema (system database)"
                ;;
            "performance_schema")
                echo "⊘ Skipping performance_schema (system database)"
                ;;
            "mysql")
                echo "⊘ Skipping mysql (system database)"
                ;;
            *)
                echo "→ Dumping database: $N"
                rotate_backups "$N.sql"
                if mysqldump -u "$USER" $PASS_ARG --opt "$N" | gzip > "$BASE/$N.sql.0.gz"; then
                    echo "  ✓ $N backed up successfully"
                else
                    echo "  ✗ Failed to backup $N"
                fi
                ;;
        esac
    done
fi

echo
echo "Backup completed at $(date)"
echo "==================================="
