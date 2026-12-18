#!/usr/bin/env bash
# Creates a public GitHub repo and pushes this folder.
# Requires GitHub CLI: https://cli.github.com  (run `gh auth login` once first)
set -e
REPO="web-hacking-notes"
git init -b main
git add .
git commit -m "Add web hacking notes: access control & privilege escalation"
gh repo create "$REPO" --public --source=. --remote=origin --push \
  --description "Beginner-friendly web hacking & vulnerability notes with diagrams, real-world examples and fixes"
gh repo edit --add-topic web-security --add-topic penetration-testing --add-topic bug-bounty \
  --add-topic owasp --add-topic cybersecurity --add-topic notes
echo "Done: https://github.com/$(gh api user -q .login)/$REPO"
