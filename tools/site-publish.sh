#!/bin/sh
# Publishes the baked site to the gh-pages branch, locally.
#
#   tools/site-publish.sh          build, check, commit to gh-pages; say what
#                                  would be pushed, and push nothing
#   tools/site-publish.sh --push   also push gh-pages to origin
#
# Refuses when the worktree is not clean, when the baked data is missing,
# or when it was baked from another version than HEAD (just site-bake
# writes the stamp it reads). The commit is made through a temporary index
# on the dist/ directory, so the worktree is not touched and gh-pages
# keeps its history: each publish is a commit on the branch's last one.
#
# For the tests (site/tests/publish.mjs):
#   --repo DIR   the repository to publish from (default: this one)
#   --dist DIR   an already built dist/ (default: build it here)
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
dist=
push=no
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) repo=$2; shift 2 ;;
    --dist) dist=$2; shift 2 ;;
    --push) push=yes; shift ;;
    *) echo "site-publish: unknown argument $1" >&2; exit 2 ;;
  esac
done
repo=$(cd "$repo" && pwd)
gitc() { git -C "$repo" "$@"; }

# 1. A clean worktree: what is published must be what is committed.
if [ -n "$(gitc status --porcelain)" ]; then
  echo "site-publish: the worktree is not clean; commit or put aside its changes first" >&2
  gitc status --short >&2
  exit 1
fi

# 2. Baked data, from this version of the source.
for f in site/public/bake/stamp.json site/public/bake/manifest.json site/public/bake/catalog.json \
  site/public/tikzflora.zip site/public/img/og.jpg; do
  if [ ! -e "$repo/$f" ]; then
    echo "site-publish: baked data missing: $f (run just site-bake)" >&2
    exit 1
  fi
done
head=$(gitc rev-parse HEAD)
stamp=$repo/site/public/bake/stamp.json
source=$(sed -n 's/.*"source": *"\([^"]*\)".*/\1/p' "$stamp")
dirty=$(sed -n 's/.*"dirty": *\([a-z]*\).*/\1/p' "$stamp")
if [ "$dirty" != false ]; then
  echo "site-publish: the baked data came from a tree with uncommitted changes (run just site-bake on a clean tree)" >&2
  exit 1
fi
if [ "$source" != "$head" ]; then
  echo "site-publish: the baked data is from ${source:-an unknown version}, HEAD is $head (run just site-bake again)" >&2
  exit 1
fi

# 3. The site, built from the baked data, and every address under the base.
if [ -z "$dist" ]; then
  echo "site-publish: building the site from the baked data"
  ( cd "$repo/site" && npm ci --no-audit --no-fund --silent && npm run build --silent )
  dist=$repo/site/dist
fi
dist=$(cd "$dist" && pwd)
echo "site-publish: checking every address under the base"
( cd "$repo" && node site/tests/base-sweep.mjs --dist "$dist" )

# 4. dist/ as a commit on gh-pages, through an index of its own: the
# worktree keeps its files, and the branch keeps its history.
: > "$dist/.nojekyll"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/site-publish.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM HUP
gitdir=$(gitc rev-parse --absolute-git-dir)
(
  cd "$dist"
  GIT_INDEX_FILE=$tmp/index git --git-dir "$gitdir" --work-tree "$dist" add -A .
)
tree=$(GIT_INDEX_FILE=$tmp/index gitc write-tree)
parent=$(gitc rev-parse -q --verify refs/heads/gh-pages || true)
if [ -n "$parent" ] && [ "$(gitc rev-parse "$parent^{tree}")" = "$tree" ]; then
  echo "site-publish: nothing to publish; gh-pages already has this tree ($(gitc log -1 --format='%h %s' "$parent"))"
  exit 0
fi
subject=$(gitc log -1 --format=%s "$head")
message="Publish the site from $head

Built from $subject."
if [ -n "$parent" ]; then
  commit=$(gitc commit-tree "$tree" -p "$parent" -m "$message")
  gitc update-ref refs/heads/gh-pages "$commit" "$parent"
else
  commit=$(gitc commit-tree "$tree" -m "$message")
  gitc update-ref refs/heads/gh-pages "$commit"
fi
echo "site-publish: committed $(gitc log -1 --format='%h %s' gh-pages) to gh-pages"

# 5. Pushing is the caller's: said, unless asked for.
if [ "$push" = yes ]; then
  gitc push origin gh-pages
else
  echo "site-publish: not pushed. To publish it, push gh-pages:"
  if [ -n "$parent" ]; then
    gitc log --oneline --no-decorate "$parent"..gh-pages | sed 's/^/  /'
  else
    gitc log --oneline --no-decorate gh-pages | sed 's/^/  /'
  fi
fi
