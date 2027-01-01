# ci-workflows

Versioned building blocks for the GitHub Actions pipelines of my repositories. Build and test steps stay in each repository.

| Action | Inputs | Outputs |
|---|---|---|
| `version` | `profile`: `simple` or `gitflow`. `release-on`: `merge` (default) or `manual` | `publish`, `is_prerelease`, `version` |
| `github-release` | `version`, `is_prerelease`, `files` | none. It writes `SHA256SUMS`, the tag `v<version>` and the release |

## When a version is published

| Run | `simple` | `gitflow` | `simple` with `manual` |
|---|---|---|---|
| Push to `master` | stable, except a merge of `chore/*` | the same | nothing, only a preview |
| By hand on `master` | refused | refused | stable |
| By hand on `hotfix/*` | pre-release | stable | nothing, only a preview |
| By hand on another branch | pre-release | pre-release | nothing, only a preview |

With `merge`, the version comes from GitVersion and the names of the merged branches. The job needs the .NET SDK 10 or newer, and downloads GitVersion from NuGet.

With `manual`, a release is **one** step from the last stable tag: minor if a `feat/*` was merged since, otherwise patch. It is refused if nothing was merged. The first version is 0.1.0. A preview has the next version with the commit, such as `0.2.0-preview.g1a2b3c4`, and `publish` is `false`.

Merges have to be merge commits, because the name of the branch is read from them.

## Use

```yaml
jobs:
  compute:
    runs-on: ubuntu-24.04
    outputs:
      publish: ${{ steps.version.outputs.publish }}
      is_prerelease: ${{ steps.version.outputs.is_prerelease }}
      version: ${{ steps.version.outputs.version }}
    steps:
      - uses: actions/checkout@<commit>
        with:
          fetch-depth: 0
      - id: version
        uses: Supaahiro/ci-workflows/version@<commit>
        with:
          profile: simple

  # The build runs here and hands its files over as an artifact.

  release:
    needs: [compute, build]
    if: needs.compute.outputs.publish == 'true'
    runs-on: ubuntu-24.04
    permissions:
      contents: write
    steps:
      - uses: actions/download-artifact@<commit>
        with:
          path: artifacts
      - uses: Supaahiro/ci-workflows/github-release@<commit>
        with:
          version: ${{ needs.compute.outputs.version }}
          is_prerelease: ${{ needs.compute.outputs.is_prerelease }}
          files: artifacts/*/*.tar.gz
```

Only the job that publishes can write, and it runs no code of the repository.

## Rules

- This repository is public. It holds generic steps only: no secrets, internal addresses or names of private systems.
- Its own runs use no self-hosted runner.
- A consumer pins a full commit SHA, with the version in a comment. It moves to a new version with a pull request of its own.
- Every step that publishes gets its permissions from the calling repository.
