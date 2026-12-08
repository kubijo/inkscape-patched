import 'common.just'

set working-directory := '..'

# Format the wrapper's own files in place
format *args:
    {{ nix_dev }} repofmt {{ args }}

# Lint the wrapper's own files
lint *args:
    {{ nix_dev }} repochk {{ args }}

# Format check, lint, tool coverage, then the hermetic flake checks
validate:
    nix run .#validate
    nix run .#coverage -- --check
    nix flake check --quiet
