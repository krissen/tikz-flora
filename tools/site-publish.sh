#!/bin/sh
# Publishes the baked site to the gh-pages branch, locally.
#
#   tools/site-publish.sh        build, check, commit to gh-pages; say what
#                               would be pushed, and push nothing
#   tools/site-publish.sh push  also push gh-pages to origin
#
# Refuses when the worktree is not clean, when the baked data is missing,
# or when it was baked from another version than HEAD (just site-bake
# writes the stamp it reads). The commit is made through a temporary index
# on the dist/ directory, so the worktree is not touched and gh-pages keeps
# its history: each publish is a commit on the branch's last one.
#
# gh-pages on origin is fetched first and the local branch follows it: a
# branch only on origin is taken from there, an origin ahead of the local
# branch is followed, and branches that have gone apart are refused, never
# merged or forced. With push, a local commit not yet on origin is pushed
# even when the site itself has not changed.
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
    push)
      if [ "$push" = yes ]; then echo "site-publish: push given twice" >&2; exit 2; fi
      push=yes; shift ;;
    --repo) repo=$2; shift 2 ;;
    --dist) dist=$2; shift 2 ;;
    *) echo "site-publish: unknown argument $1 (only push, --repo DIR and --dist DIR)" >&2; exit 2 ;;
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

# 4. Where origin's gh-pages stands, before anything is built on it.
origin=unknown
origin_tip=
if gitc remote get-url origin >/dev/null 2>&1; then
  if gitc ls-remote --exit-code --heads origin gh-pages >/dev/null 2>&1; then
    if gitc fetch -q origin gh-pages; then
      origin_tip=$(gitc rev-parse -q --verify refs/remotes/origin/gh-pages || true)
    fi
    if [ -n "$origin_tip" ]; then origin=has; else origin=unreachable; fi
  elif [ $? -eq 2 ]; then
    origin=none
  else
    origin=unreachable
  fi
else
  origin=missing
fi

local_tip=$(gitc rev-parse -q --verify refs/heads/gh-pages || true)
case "$origin" in
  has)
    if [ -z "$local_tip" ]; then
      gitc update-ref refs/heads/gh-pages "$origin_tip"
      local_tip=$origin_tip
      echo "site-publish: gh-pages exists only on origin; starting from it"
    elif [ "$local_tip" != "$origin_tip" ]; then
      if gitc merge-base --is-ancestor "$local_tip" "$origin_tip"; then
        gitc update-ref refs/heads/gh-pages "$origin_tip" "$local_tip"
        local_tip=$origin_tip
        echo "site-publish: gh-pages on origin is ahead; following it"
      elif gitc merge-base --is-ancestor "$origin_tip" "$local_tip"; then
        echo "site-publish: gh-pages has $(gitc rev-list --count "$origin_tip..$local_tip") commit(s) not on origin"
      else
        echo "site-publish: gh-pages and origin/gh-pages have gone apart; refusing, nothing changed" >&2
        echo "  local $local_tip, origin $origin_tip" >&2
        exit 1
      fi
    fi ;;
  none)
    echo "site-publish: origin has no gh-pages yet" ;;
  unreachable)
    if [ "$push" = yes ]; then
      echo "site-publish: origin cannot be reached, so nothing can be pushed; refusing" >&2
      exit 1
    fi
    echo "site-publish: origin cannot be reached; its gh-pages is unknown, working from the local branch" ;;
  missing)
    if [ "$push" = yes ]; then
      echo "site-publish: there is no origin remote to push to; refusing" >&2
      exit 1
    fi
    echo "site-publish: there is no origin remote; gh-pages on origin is unknown" ;;
esac

# 5. dist/ as a commit on gh-pages, through an index of its own: the
# worktree keeps its files, and the branch keeps its history.
: > "$dist/.nojekyll"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/site-publish.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM HUP
gitdir=$(gitc rev-parse --absolute-git-dir)
(
  cd "$dist"
  GIT_INDEX_FILE=$tmp/index git --git-dir "$gitdir" --work-tree "$dist" add -A -f .
)
# The commit must hold every file of dist/, whatever the ignore files say.
# -z for names git would quote (spaces, accents, anything not ASCII); the
# byte count is zero exactly when nothing is listed.
extra=$(GIT_INDEX_FILE=$tmp/index git --git-dir "$gitdir" --work-tree "$dist" ls-files -o -z | wc -c | tr -d ' ')
missing=$(GIT_INDEX_FILE=$tmp/index git --git-dir "$gitdir" --work-tree "$dist" ls-files -d -z | wc -c | tr -d ' ')
if [ "$extra" -ne 0 ] || [ "$missing" -ne 0 ]; then
  echo "site-publish: the commit would not hold every file of dist/ ($extra bytes of names not added, $missing missing); refusing" >&2
  GIT_INDEX_FILE=$tmp/index git --git-dir "$gitdir" --work-tree "$dist" ls-files -o | head -20 >&2
  exit 1
fi
tree=$(GIT_INDEX_FILE=$tmp/index gitc write-tree)
if [ -n "$local_tip" ] && [ "$(gitc rev-parse "$local_tip^{tree}")" = "$tree" ]; then
  echo "site-publish: the site has not changed; nothing new to commit"
else
  subject=$(gitc log -1 --format=%s "$head")
  message="Publish the site from $head

Built from $subject."
  if [ -n "$local_tip" ]; then
    commit=$(gitc commit-tree "$tree" -p "$local_tip" -m "$message")
    gitc update-ref refs/heads/gh-pages "$commit" "$local_tip"
  else
    commit=$(gitc commit-tree "$tree" -m "$message")
    gitc update-ref refs/heads/gh-pages "$commit"
  fi
  local_tip=$commit
  echo "site-publish: committed $(gitc log -1 --format='%h %s' gh-pages) to gh-pages"
fi

# 6. Pushing is the caller's: done only when asked, never forced.
ahead=no
if [ -n "$local_tip" ] && [ "$local_tip" != "$origin_tip" ]; then
  if [ -z "$origin_tip" ] || gitc merge-base --is-ancestor "$origin_tip" "$local_tip"; then
    ahead=yes
  fi
fi
if [ "$push" = yes ]; then
  if [ "$ahead" = yes ]; then
    if ! gitc push origin gh-pages; then
      echo "site-publish: origin refused the push of gh-pages; the local commit is kept" >&2
      exit 1
    fi
  else
    echo "site-publish: already published; origin's gh-pages is ${origin_tip:-absent}"
  fi
elif [ "$origin" = has ] || [ "$origin" = none ]; then
  if [ "$ahead" = yes ]; then
    echo "site-publish: waiting to be pushed (origin's gh-pages is ${origin_tip:-absent}):"
    if [ -n "$origin_tip" ]; then
      gitc log --oneline --no-decorate "$origin_tip"..gh-pages | sed 's/^/  /'
    else
      gitc log --oneline --no-decorate gh-pages | sed 's/^/  /'
    fi
  else
    echo "site-publish: origin's gh-pages is up to date"
  fi
else
  echo "site-publish: origin's gh-pages is unknown; the local gh-pages is ${local_tip:-absent}"
fi
