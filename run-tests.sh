#!/usr/bin/env bash
# Script: run-tests.sh
# Objective: Simplify running BATS test suites remotely on cluster nodes.

if [ "$#" -lt 1 ]; then
    echo "Usage: $0 <path-to-bats-file> [target-node]"
    echo "Example: $0 tests/01-prereqs.bats 192.168.100.11"
    exit 1
fi

TEST_FILE=$1
# Default to node1 if no target is provided
TARGET_NODE=${2:-"192.168.100.11"}
TEST_BASENAME=$(basename "$TEST_FILE")
REMOTE_PATH="/tmp/$TEST_BASENAME"
SSH_OPTS="-o StrictHostKeyChecking=no -o LogLevel=ERROR"

if [ ! -f "$TEST_FILE" ]; then
    echo "Error: Test file '$TEST_FILE' not found."
    exit 1
fi

echo "=> Running $TEST_BASENAME on $TARGET_NODE..."

# Ensure bats is installed on the target
ssh $SSH_OPTS root@$TARGET_NODE "if ! command -v bats &> /dev/null; then dnf install -y epel-release && dnf install -y bats; fi" > /dev/null

# Copy the test file securely
scp $SSH_OPTS "$TEST_FILE" root@$TARGET_NODE:"$REMOTE_PATH"

# Execute the test and stream output back
ssh $SSH_OPTS root@$TARGET_NODE "bats $REMOTE_PATH"
