#!/usr/bin/env bash
# Run only the release automation from main. Never evaluate workflow inputs as code.
set -euo pipefail
[[ "$GITHUB_REPOSITORY" == VariantConst/Marchkov-Helper && "$GITHUB_REF" == refs/heads/main ]]
if [[ "$MODE" == check ]]; then
  version=$(awk '$1=="version:"{print $2;exit}' pubspec.yaml)
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[1-9][0-9]*$ ]]
  printf 'sha=%s\nversion=%s\nnumber=%s\n' "$(git rev-parse HEAD)" "${version%+*}" "${version##*+}" >> "$GITHUB_OUTPUT"
  exit 0
fi
[[ "$MODE" == publish ]]
if [[ "$GITHUB_EVENT_NAME" == workflow_run ]]; then
  [[ "$SOURCE_REPO" == "$GITHUB_REPOSITORY" && "$SOURCE_SHA" =~ ^[a-f0-9]{40}$ ]]
  tag="$SOURCE_BRANCH"
  if [[ "$SOURCE_EVENT" == workflow_dispatch && "$tag" == main ]]; then
    tag="v$(git show "$SOURCE_SHA:pubspec.yaml" | awk '$1=="version:"{split($2,v,"[+]");print v[1]}')"
  fi
else
  tag="$INPUT_TAG"
fi
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Expected a stable vX.Y.Z tag'; exit 1; }
sha=$(git rev-parse --verify "refs/tags/$tag^{commit}")
git merge-base --is-ancestor "$sha" HEAD || { echo 'Release must be on main'; exit 1; }
if [[ "$GITHUB_EVENT_NAME" == workflow_run ]]; then
  [[ "$sha" == "$SOURCE_SHA" ]] || { echo 'Tag moved after Android release'; exit 1; }
fi
version=$(git show "$sha:pubspec.yaml" | awk '$1=="version:"{print $2;exit}')
[[ "${version%+*}" == "${tag#v}" && "${version##*+}" =~ ^[1-9][0-9]*$ ]]
if [[ "$MODE" != check ]]; then
  gh api "repos/$GITHUB_REPOSITORY/releases/tags/$tag" | python3 -c '
import json, sys
r = json.load(sys.stdin)
tag = sys.argv[1]
if (r["draft"] or r["prerelease"] or r["tag_name"] != tag or
    not any(a["name"] == f"marchkov-helper-{tag}.apk" and a["state"] == "uploaded" for a in r["assets"])):
    sys.exit("Require a published stable Android release")
' "$tag"
fi
{
  echo "version=${tag#v}"
  echo "number=${version##*+}"
  echo "sha=$sha"
} >> "$GITHUB_OUTPUT"
