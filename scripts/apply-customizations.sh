#!/bin/bash
# Re-applies the orb_sdk fork customizations on top of a pristine upstream
# orbcorp/orb-python tree. Safe to run more than once.
set -euo pipefail

cd "$(dirname "$0")/.."

echo "Applying orb_sdk customizations..."

# Rename module directory if upstream restored 'orb'
if [ -d "src/orb" ]; then
  echo "Renaming src/orb -> src/orb_sdk"
  rm -rf src/orb_sdk
  mv src/orb src/orb_sdk
fi

# Update imports in src/ and tests/
echo "Updating imports in src/ and tests/"
find src tests -name "*.py" -exec sed -i \
  -e 's/from orb\([^_]\)/from orb_sdk\1/g' \
  -e 's/from orb$/from orb_sdk/g' \
  -e 's/import orb\([^_]\)/import orb_sdk\1/g' \
  -e 's/import orb$/import orb_sdk/g' {} +

# Update mock.patch strings and error messages in tests
echo "Updating mock.patch and error message strings in tests/"
find tests -name "*.py" -exec sed -i \
  -e "s/\"orb\._/\"orb_sdk._/g" \
  -e "s/'orb\._/'orb_sdk._/g" {} +

# Update scripts/lint import check
echo "Updating scripts/lint import check"
sed -i "s/python -c 'import orb'/python -c 'import orb_sdk'/" scripts/lint

# Remove pydantic v1 tests (we only use pydantic v2)
echo "Removing pydantic v1 tests from scripts/test"
sed -i '/# Skip Pydantic v1 tests/,/^    fi$/d' scripts/test

# Update pyproject.toml
echo "Updating pyproject.toml"
sed -i \
  -e 's/^name = "orb-billing"/name = "orb_sdk"/' \
  -e 's/packages = \["src\/orb"\]/packages = ["src\/orb_sdk"]/' \
  -e "s/\"check:importable\" = \"python -c 'import orb'\"/\"check:importable\" = \"python -c 'import orb_sdk'\"/" \
  -e 's/--verifytypes orb /--verifytypes orb_sdk /' \
  -e "s/exclude = \(\[[\"']\)src\/orb\/_files.py/exclude = \1src\/orb_sdk\/_files.py/" \
  -e 's/known-first-party = \["orb", "tests"\]/known-first-party = ["orb_sdk", "tests"]/' \
  pyproject.toml

# Disable import sorting lint (orb->orb_sdk changes sort order)
if ! grep -q '"I001"' pyproject.toml; then
  echo "Disabling I001 import sorting lint"
  sed -i '0,/^ignore = \[/s//ignore = [\n  # import sorting - disabled because orb->orb_sdk rename changes sort order\n  "I001",/' pyproject.toml
fi

# Keep only the fork's own workflows: this private fork does not publish to
# PyPI or run upstream's release/staging automation.
echo "Removing upstream-only workflows"
find .github/workflows -type f ! -name ci.yml ! -name sync-upstream.yml -delete

# Upstream CI uses self-hosted runs-on runners that this fork does not have
echo "Pointing CI at GitHub-hosted runners"
sed -i 's/^\(\s*runs-on:\) runs-on=.*$/\1 ubuntu-latest/' .github/workflows/ci.yml

# Refresh uv.lock and requirements-dev.lock for the renamed package
if command -v uv >/dev/null 2>&1; then
  echo "Refreshing uv.lock and requirements-dev.lock"
  uv lock --quiet
  uv export -o requirements-dev.lock --no-hashes --quiet
fi

# Fail loudly if any customization did not apply
echo "Verifying customizations"
errors=0
check() {
  if ! eval "$1"; then
    echo "ERROR: $2" >&2
    errors=1
  fi
}
check '[ ! -e src/orb ] && [ -d src/orb_sdk ]' "src/orb_sdk missing or src/orb still present"
check '! grep -rqE "^\s*(from orb( |\.)|import orb( |\.|$))" src tests' "unrenamed orb imports remain"
check 'grep -q "^name = \"orb_sdk\"" pyproject.toml' "pyproject name is not orb_sdk"
check 'grep -q "packages = \[\"src/orb_sdk\"\]" pyproject.toml' "pyproject wheel packages not src/orb_sdk"
check '! grep -q "src/orb/" pyproject.toml' "pyproject still references src/orb/"
check 'grep -q "known-first-party = \[\"orb_sdk\"" pyproject.toml' "ruff known-first-party not updated"
check 'grep -q "import orb_sdk" scripts/lint' "scripts/lint import check not updated"
check '! grep -q "pydantic-v1" scripts/test' "scripts/test still runs pydantic v1 tests"
check '! grep -q "runs-on=" .github/workflows/ci.yml' "ci.yml still uses runs-on runners"
check '[ ! -e .github/workflows/publish-pypi.yml ]' "publish-pypi.yml still present"
check '! grep -rq "^<<<<<<< " src tests pyproject.toml uv.lock' "conflict markers remain"
if [ "$errors" -ne 0 ]; then
  echo "Customizations did not apply cleanly" >&2
  exit 1
fi

echo "Customizations applied successfully"
