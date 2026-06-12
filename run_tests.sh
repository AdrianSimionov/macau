#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ENGINE="$SCRIPT_DIR/macau"
TEST_DIR="$SCRIPT_DIR/tests"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BOLD='\033[1m'
NC='\033[0m'

if [ ! -f "$ENGINE" ]; then
    echo -e "${RED}Error: macau binary not found at $ENGINE${NC}"
    echo "Run 'make' first to build the interpreter."
    exit 1
fi

if [ ! -x "$ENGINE" ]; then
    echo -e "${RED}Error: macau is not executable${NC}"
    exit 1
fi

TEST_FILES=()
while IFS= read -r -d '' file; do
    TEST_FILES+=("$file")
done < <(find "$TEST_DIR" -name 'test_*.mcs' -print0 | sort -z)

if [ ${#TEST_FILES[@]} -eq 0 ]; then
    echo -e "${YELLOW}No test files found in $TEST_DIR/test_*.mcs${NC}"
    exit 0
fi

echo -e "${BOLD}Test Suite${NC}"
echo "=================="
echo ""

TOTAL=0
PASSED=0
FAILED=0
FAILURES=()
TIMEOUT=10

for test_file in "${TEST_FILES[@]}"; do
    test_name=$(basename "$test_file" .mcs)
    TOTAL=$((TOTAL + 1))

    stdout_file=$(mktemp)
    stderr_file=$(mktemp)

    if command -v gtimeout &>/dev/null; then
        gtimeout "$TIMEOUT" "$ENGINE" "$test_file" >"$stdout_file" 2>"$stderr_file"
        exit_code=$?
    elif command -v timeout &>/dev/null; then
        timeout "$TIMEOUT" "$ENGINE" "$test_file" >"$stdout_file" 2>"$stderr_file"
        exit_code=$?
    else
        "$ENGINE" "$test_file" >"$stdout_file" 2>"$stderr_file"
        exit_code=$?
    fi

    stdout=$(cat "$stdout_file")
    stderr=$(cat "$stderr_file")
    rm -f "$stdout_file" "$stderr_file"

    if [ $exit_code -ne 0 ]; then
        FAILED=$((FAILED + 1))
        failure_msg="EXIT CODE $exit_code"
        if [ -n "$stderr" ]; then
            failure_msg="$failure_msg | stderr: $(echo "$stderr" | head -3)"
        fi
        FAILURES+=("$test_name: $failure_msg")
        echo -e "  ${RED}FAIL${NC}  $test_name (exit code $exit_code)"
    elif echo "$stdout" | grep -q "PASS"; then
        PASSED=$((PASSED + 1))
        echo -e "  ${GREEN}PASS${NC}  $test_name"
    else
        FAILED=$((FAILED + 1))
        if echo "$stdout" | grep -q "FAIL"; then
            fail_line=$(echo "$stdout" | grep "FAIL" | head -1)
            FAILURES+=("$test_name: $fail_line")
            echo -e "  ${RED}FAIL${NC}  $test_name"
        else
            FAILURES+=("$test_name: No PASS or FAIL in output | stdout: $(echo "$stdout" | head -3)")
            echo -e "  ${RED}FAIL${NC}  $test_name (no PASS/FAIL in output)"
        fi
    fi
done

echo ""
echo "=================="
echo -e "${BOLD}Results: $TOTAL total, ${GREEN}$PASSED passed${NC}, ${RED}$FAILED failed${NC}"

if [ $FAILED -gt 0 ]; then
    echo ""
    echo -e "${RED}Failures:${NC}"
    for fail in "${FAILURES[@]}"; do
        echo -e "  ${RED}✗${NC} $fail"
    done
    echo ""
    exit 1
fi

echo ""
echo -e "${GREEN}All tests passed!${NC}"
exit 0
