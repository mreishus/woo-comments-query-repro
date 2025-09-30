#!/usr/bin/env bash
set -euo pipefail

# Check dataset1
if [ -f datasets/dataset1.sql ]; then
    echo "Using existing datasets/dataset1.sql"
elif [ -f datasets/dataset1.sql.gz ]; then
    echo "Unzipping datasets/dataset1.sql.gz..."
    gunzip -k datasets/dataset1.sql.gz
else
    echo "Error: datasets/dataset1.sql not found (neither .sql nor .sql.gz exists)"
    exit 1
fi

# Check dataset2
if [ -f datasets/dataset2.sql ]; then
    echo "Using existing datasets/dataset2.sql"
elif [ -f datasets/dataset2.sql.gz ]; then
    echo "Unzipping datasets/dataset2.sql.gz..."
    gunzip -k datasets/dataset2.sql.gz
else
    echo "Error: datasets/dataset2.sql not found (neither .sql nor .sql.gz exists)"
    exit 1
fi

if [ -f datasets/dataset3.sql ]; then
    echo "Using existing datasets/dataset3.sql"
elif [ -f datasets/dataset3.sql.gz ]; then
    echo "Unzipping datasets/dataset3.sql.gz..."
    gunzip -k datasets/dataset3.sql.gz
else
    echo "Error: datasets/dataset3.sql not found (neither .sql nor .sql.gz exists)"
    exit 1
fi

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

echo
echo -e "${BOLD}${BLUE}===============================================================${NC}"
echo -e "${BOLD}${GREEN}Dataset Information${NC}"
echo -e "${BLUE}===============================================================${NC}"
echo -e "  * ${BLUE}Tables:${NC} wp_posts, wp_comments"
echo

echo -e "${BOLD}${YELLOW}Dataset 1:${NC} Order-Note Heavy (like a particular client)"
echo -e "  * ${BLUE}Purpose:${NC} Mirror a particular large Woo store"
echo -e "  * ${BLUE}Scale:${NC} ~509k comments (~503k order notes, ~6.2k reviews); ~460 products"
echo

echo -e "${BOLD}${YELLOW}Dataset 2:${NC} Recency Spike & Large Amount of Regular Blog Comments"
echo -e "  * ${BLUE}Purpose:${NC} Stress head-of-log queries with a 2-day burst"
echo -e "  * ${BLUE}Scale:${NC} ~904k comments (~547k order notes, ~328k blog comments, ~30k webhook/action logs)"
echo

echo -e "${BOLD}${YELLOW}Dataset 3:${NC} WooCommerce Store (smaller size)"
echo -e "  • ${BLUE}Purpose:${NC} Realistic store workload"
echo -e "  • ${BLUE}Scale:${NC} ~21 months; ~840 products; ~24k orders; ~78-80k order notes; ~1200 reviews; ~300 blog comments"
echo
echo -e "${YELLOW}Running benchmarks on DS1-DS3...${NC}"
echo -e "${BLUE}===============================================================${NC}"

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
touch "$GENERATED_DIR/bench.sql"  # ensure exists

REPEATS="${REPEATS:-3}"   # set via env: REPEATS=3 ./run.sh
WARMUPS="${WARMUPS:-1}"   # set via env: WARMUPS=0 ./run.sh
RUN_NAME="${RUN_NAME:-}"  # set via env: RUN_NAME="idx_user_date" ./run.sh
if ! [[ "$REPEATS" =~ ^[0-9]+$ ]] || [ "$REPEATS" -lt 1 ]; then REPEATS=3; fi
if ! [[ "$WARMUPS" =~ ^[0-9]+$ ]]; then WARMUPS=0; fi
echo -e "${BLUE}Repeat config: ${REPEATS} runs, ${WARMUPS} warm-up(s)${NC}"
if [ -n "$RUN_NAME" ]; then
  echo -e "${GREEN}Run name: ${BOLD}${RUN_NAME}${NC}"
fi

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

  # compute median offsets once for codegen
  local n="$REPEATS"
  local median_stmt=""
  if [ $((n % 2)) -eq 0 ]; then
    # even: average the two middle values
    local o1=$((n/2 - 1))
    local o2=$((n/2))
    median_stmt="SELECT AVG(d_ms) FROM (
                   SELECT d_ms FROM tmp_durations ORDER BY d_ms LIMIT ${o1},1
                   UNION ALL
                   SELECT d_ms FROM tmp_durations ORDER BY d_ms LIMIT ${o2},1
                 ) m"
  else
    # odd: take the middle value
    local o=$(((n - 1)/2))
    median_stmt="SELECT d_ms FROM tmp_durations ORDER BY d_ms LIMIT ${o},1"
  fi

  for f in $(ls -1 "$QUERIES_DIR"/*.sql 2>/dev/null || true); do
    [ -e "$f" ] || continue

    # Extract name from comment or use basename
    name=$(grep -m1 -E '^--\s*name:' "$f" | sed -E 's/^--\s*name:\s*//')

    if [ -z "$name" ]; then
      # No name comment found - warn the user and generate a name
      basename_no_ext=$(basename "$f" .sql)
      name="${basename_no_ext}"

      echo -e "${YELLOW}⚠ Warning: No '-- name: ...' comment found in $f${NC}"
      echo -e "${YELLOW}  Using filename as query name: '${name}'${NC}"
      echo -e "${YELLOW}  To fix this, add a comment like: ${BOLD}-- name: Your Query Name${NC}"
      echo -e "${YELLOW}  at the top of $f${NC}"
      echo
    fi

    # ensure trailing semicolon
    if ! tail -n 1 "$f" | grep -qE ';\s*$'; then
      printf '%s\n' "$(cat "$f")" > "$f.tmp"
      echo ';' >> "$f.tmp"
      mv "$f.tmp" "$f"
    fi

    {
      echo
      echo "SELECT CONCAT('--- ', @DATASET, IFNULL(CONCAT(' ', @PHASE), ''), ': ${name} EXPLAIN ---') AS _;"
      echo "EXPLAIN"
      cat "$f"

      echo
      echo "-- measured runs for median"
      echo "DROP TEMPORARY TABLE IF EXISTS tmp_durations;"
      echo "CREATE TEMPORARY TABLE tmp_durations (d_ms DECIMAL(10,3) NOT NULL);"
      echo "TRUNCATE tmp_durations;"

      # warm-ups (ignored)
      if [ "$WARMUPS" -gt 0 ]; then
        for j in $(seq 1 "$WARMUPS"); do
          echo "/* warm-up ${j} (ignored) */"
          echo "SET @start = NOW(6);"
          cat "$f"
          echo "SET @end = NOW(6);"
        done
      fi

      # measured runs
      for j in $(seq 1 "$REPEATS"); do
        echo "/* run ${j} */"
        echo "SET @start = NOW(6);"
        cat "$f"
        echo "SET @end = NOW(6);"
        echo "INSERT INTO tmp_durations SELECT TIMESTAMPDIFF(MICROSECOND, @start, @end)/1000;"
      done

      # stats
      echo "SET @median := (${median_stmt});"
      echo "SET @min := (SELECT MIN(d_ms) FROM tmp_durations);"
      echo "SET @max := (SELECT MAX(d_ms) FROM tmp_durations);"
      echo "SET @avg := (SELECT AVG(d_ms) FROM tmp_durations);"

      # preview (appears in .out files)
      echo "SELECT CONCAT('Runs (ms): ', GROUP_CONCAT(d_ms ORDER BY d_ms SEPARATOR ', ')) AS _ FROM tmp_durations;"
      echo "SELECT CONCAT('Stats — median: ', @median, '  avg: ', ROUND(@avg,3), '  min: ', @min, '  max: ', @max) AS _;"

      # summary row: store the median only
      echo "INSERT INTO query_times (query_name, start_time, end_time, duration_ms)"
      if [ -n "$RUN_NAME" ]; then
        echo "VALUES (CONCAT(version(), ' [${RUN_NAME}] ', @DATASET, IFNULL(CONCAT(' ', @PHASE), ''), ': ${name} (median of ${REPEATS})'), NOW(6), NOW(6), @median);"
      else
        echo "VALUES (CONCAT(version(), ' ', @DATASET, IFNULL(CONCAT(' ', @PHASE), ''), ': ${name} (median of ${REPEATS})'), NOW(6), NOW(6), @median);"
      fi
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
  echo -e "${BOLD}${BLUE}===============================================================${NC}"
  echo -e "${BOLD}${GREEN}$description${NC}"
  echo -e "${BLUE}===============================================================${NC}"

  # Show version
  $DC exec -T "$container" $client --version

  # Run SQL and capture output
  if $DC exec -T "$container" sh -lc "$client -uroot -proot -D repro --table < /dev/stdin" < "$sql_file" > "$output_file" 2>&1; then
    echo -e "${GREEN}✓ Completed successfully${NC}"

    # Count number of queries (looking for "Stats — median:" lines which appear once per query)
    num_queries=$(grep -c "Stats — median:" "$output_file" || echo 0)

    # Calculate lines to show:
    # - Show last 2-3 lines per query (Stats line + Runs line + separator)
    # - But cap at 30 lines for very large sets
    # - Minimum of 12 lines for small sets
    lines_to_show=$((num_queries * 3))
    if [ $lines_to_show -lt 12 ]; then
      lines_to_show=12
    elif [ $lines_to_show -gt 30 ]; then
      lines_to_show=30
    fi

    # Show summary of output
    echo -e "${YELLOW}Output preview (${num_queries} queries):${NC}"
    tail -n $lines_to_show "$output_file" | sed 's/^/  /'

    total_lines=$(wc -l < "$output_file")
    if [ $total_lines -gt $lines_to_show ]; then
      echo -e "  ${YELLOW}... (${total_lines} total lines, see $output_file for full output)${NC}"
    fi
  else
    echo -e "${RED}✗ Failed with error${NC}"
    echo -e "${RED}Error output:${NC}"
    tail -n 20 "$output_file" | sed 's/^/  /'
  fi
}

# Run tests
if [ -n "$RUN_NAME" ]; then
  mysql_out="outputs/mysql80_${RUN_NAME}.out"
  mariadb_out="outputs/mariadb114_${RUN_NAME}.out"
  desc_suffix=" (${RUN_NAME})"
else
  mysql_out="outputs/mysql80.out"
  mariadb_out="outputs/mariadb114.out"
  desc_suffix=""
fi

run_sql mysql80 mysql "MySQL 8.0 Test${desc_suffix}" repro.sql "$mysql_out"
run_sql mariadb114 mariadb "MariaDB 11.4 Test${desc_suffix}" repro.sql "$mariadb_out"

echo
echo -e "${BOLD}${BLUE}===============================================================${NC}"
echo -e "${BOLD}${GREEN}Comparison Summary${NC}"
if [ -n "$RUN_NAME" ]; then
  echo -e "${BOLD}${YELLOW}Run: ${RUN_NAME}${NC}"
fi
echo -e "${BLUE}===============================================================${NC}"

echo
echo -e "${BOLD}${GREEN}All outputs saved under ./outputs/${NC}"
echo -e "  • ${BLUE}${mysql_out}${NC} - Full MySQL 8.0 output"
echo -e "  • ${BLUE}${mariadb_out}${NC} - Full MariaDB 11.4 output"
echo
echo -e "${YELLOW}To see full outputs:${NC}"
echo "  cat ${mysql_out}"
echo "  cat ${mariadb_out}"
echo
echo -e "${YELLOW}To compare side by side:${NC}"
echo "  diff -y ${mysql_out} ${mariadb_out} | less"
