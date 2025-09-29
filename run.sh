#!/usr/bin/env bash
set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color
BOLD='\033[1m'

# Detect docker compose
if command -v docker-compose >/dev/null 2>&1; then
  DC="docker-compose"
else
  DC="docker compose"
fi

echo -e "${BLUE}Using: $DC${NC}"

# Start databases
$DC up -d

# Wait for services
wait_for() {
  local svc="$1"
  local client="$2"
  echo -en "${YELLOW}Waiting for $svc to be ready${NC}"
  for i in $(seq 1 120); do
    if $DC exec -T "$svc" $client -uroot -proot -e "SELECT 1" >/dev/null 2>&1; then
      echo -e " ${GREEN}✓ ready${NC}"
      return 0
    fi
    echo -n "."
    sleep 2
  done
  echo
  echo -e "${RED}ERROR: timed out waiting for $svc${NC}"
  exit 1
}

wait_for mysql80 mysql
wait_for mariadb114 mariadb

mkdir -p outputs

QUERIES_DIR="queries"
GENERATED_DIR="_generated"

mkdir -p "$QUERIES_DIR" "$GENERATED_DIR"

# build a single bench file that:
#  - prints a section header with @DATASET and query name
#  - runs EXPLAIN <query>
#  - times <query> and records into query_times
generate_bench_file() {
  local out="$GENERATED_DIR/bench.sql"
  : > "$out"
  {
    echo "-- Auto-generated. Do not edit. Built by run.sh"
    echo "USE repro;"
  } >> "$out"

  # iterate deterministically
  for f in $(ls -1 "$QUERIES_DIR"/*.sql 2>/dev/null || true); do
    [ -e "$f" ] || continue
    # extract pretty name from leading comment or fall back to filename
    name=$(grep -m1 -E '^--\s*name:' "$f" | sed -E 's/^--\s*name:\s*//')
    [ -n "$name" ] || name=$(basename "$f" .sql)

    # ensure the file ends with ';' (so we can safely paste twice)
    if ! tail -n 1 "$f" | grep -qE ';\s*$'; then
      echo "WARNING: $f has no trailing ';' — adding one for you."
      printf '%s\n' "$(cat "$f")" > "$f.tmp"
      echo ';' >> "$f.tmp"
      mv "$f.tmp" "$f"
    fi

    {
      echo
      echo "SELECT CONCAT('--- ', @DATASET, IFNULL(CONCAT(' ', @PHASE), ''), ': $name EXPLAIN ---') AS _;"

      echo "EXPLAIN"
      cat "$f"
      echo
      echo "SET @start = NOW(6);"
      cat "$f"
      echo "SET @end = NOW(6);"
      echo "INSERT INTO query_times (query_name, start_time, end_time, duration_ms)"
      echo "VALUES (CONCAT(version(), ' ', @DATASET, IFNULL(CONCAT(' ', @PHASE), ''), ': $name'), @start, @end,"
      echo "        TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000);"
    } >> "$out"
  done
}

generate_bench_file

# Function to run SQL and format output
run_sql() {
  local container=$1
  local client=$2
  local description=$3
  local sql_file=$4
  local output_file=$5
  
  echo
  echo -e "${BOLD}${BLUE}═══════════════════════════════════════════════════════════════${NC}"
  echo -e "${BOLD}${GREEN}$description${NC}"
  echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"
  
  # Show version
  $DC exec -T "$container" $client --version
  
  # Run SQL and capture output
  if $DC exec -T "$container" sh -lc "$client -uroot -proot -D repro --table < /dev/stdin" < "$sql_file" > "$output_file" 2>&1; then
    echo -e "${GREEN}✓ Completed successfully${NC}"
    
    # Show summary of output
    echo -e "${YELLOW}Output preview:${NC}"
    tail -n 12 "$output_file" | sed 's/^/  /'

    if [ $(wc -l < "$output_file") -gt 20 ]; then
      echo -e "  ${YELLOW}... ($(wc -l < "$output_file") total lines, see $output_file for full output)${NC}"
    fi
  else
    echo -e "${RED}✗ Failed with error${NC}"
    echo -e "${RED}Error output:${NC}"
    tail -n 20 "$output_file" | sed 's/^/  /'
  fi
}

# Run tests
run_sql mysql80 mysql "MySQL 8.0 Test" repro.sql outputs/mysql80.out
run_sql mariadb114 mariadb "MariaDB 11.4 Test" repro.sql outputs/mariadb114.out

echo
echo -e "${BOLD}${BLUE}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}${GREEN}Comparison Summary${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"

echo
echo -e "${BOLD}${GREEN}All outputs saved under ./outputs/${NC}"
echo -e "  • ${BLUE}outputs/mysql80.out${NC} - Full MySQL 8.0 output"
echo -e "  • ${BLUE}outputs/mariadb114.out${NC} - Full MariaDB 11.4 output"
echo
echo -e "${YELLOW}To see full outputs:${NC}"
echo "  cat outputs/mysql80.out"
echo "  cat outputs/mariadb114.out"
echo
echo -e "${YELLOW}To compare side by side:${NC}"
echo "  diff -y outputs/mysql80.out outputs/mariadb114.out | less"
