#!/bin/bash
set -e

echo "Applying orb_sdk customizations..."

# Rename module directory if upstream merge restored 'orb'
if [ -d "src/orb" ]; then
  echo "Renaming src/orb -> src/orb_sdk"
  rm -rf src/orb_sdk 2>/dev/null || true
  mv src/orb src/orb_sdk
fi

# Update all internal imports in src/
echo "Updating imports in src/"
find src -name "*.py" -exec sed -i 's/from orb\([^_]\)/from orb_sdk\1/g' {} +
find src -name "*.py" -exec sed -i 's/from orb$/from orb_sdk/g' {} +
find src -name "*.py" -exec sed -i 's/import orb\([^_]\)/import orb_sdk\1/g' {} +
find src -name "*.py" -exec sed -i 's/import orb$/import orb_sdk/g' {} +

# Update imports in tests/
echo "Updating imports in tests/"
find tests -name "*.py" -exec sed -i 's/from orb\([^_]\)/from orb_sdk\1/g' {} +
find tests -name "*.py" -exec sed -i 's/from orb$/from orb_sdk/g' {} +
find tests -name "*.py" -exec sed -i 's/import orb\([^_]\)/import orb_sdk\1/g' {} +
find tests -name "*.py" -exec sed -i 's/import orb$/import orb_sdk/g' {} +

# Update mock.patch strings and error messages in tests
echo "Updating mock.patch and error message strings in tests/"
find tests -name "*.py" -exec sed -i "s/\"orb\._/\"orb_sdk._/g" {} +
find tests -name "*.py" -exec sed -i "s/'orb\._/'orb_sdk._/g" {} +

# Update scripts/lint import check
echo "Updating scripts/lint import check"
sed -i "s/python -c 'import orb'/python -c 'import orb_sdk'/" scripts/lint

# Remove pydantic v1 tests (we only use pydantic v2)
echo "Removing pydantic v1 tests from scripts/test"
sed -i '/Running Pydantic v1 tests/d' scripts/test
sed -i '/nox -s test-pydantic-v1/d' scripts/test

# Update pyproject.toml
echo "Updating pyproject.toml"
sed -i 's/name = "orb-billing"/name = "orb_sdk"/' pyproject.toml
sed -i 's/packages = \["src\/orb"\]/packages = ["src\/orb_sdk"]/' pyproject.toml
sed -i "s/\"check:importable\" = \"python -c 'import orb'\"/\"check:importable\" = \"python -c 'import orb_sdk'\"/" pyproject.toml
sed -i 's/--verifytypes orb /--verifytypes orb_sdk /' pyproject.toml
sed -i "s/exclude = \['src\/orb\/_files.py'/exclude = ['src\/orb_sdk\/_files.py'/" pyproject.toml
sed -i 's/known-first-party = \["orb", "tests"\]/known-first-party = ["orb_sdk", "tests"]/' pyproject.toml

# Disable import sorting lint (orb->orb_sdk changes sort order)
echo "Disabling I001 import sorting lint"
sed -i 's/ignore = \[/ignore = [\n  # import sorting - disabled because orb->orb_sdk rename changes sort order\n  "I001",/' pyproject.toml

echo "Customizations applied successfully"
