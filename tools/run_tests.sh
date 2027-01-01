#!/usr/bin/env bash
# Preserve the existing command line on Unix and Git Bash.
if [[ -z "${PYTHON:-}" && ( "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ) ]]; then PYTHON=python; fi
exec "${PYTHON:-python3}" "$(dirname "$0")/run_tests.py" "$@"
