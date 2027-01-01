# ci-workflows

Versioned building blocks for the GitHub Actions pipelines of my repositories: the version of a build, the decision to publish, image tags and the GitHub Release. Build and test steps stay in each repository.

**Status:** empty. The first version is in preparation.

## Rules

- This repository is public. It holds generic steps only: no secrets, internal addresses or names of private systems.
- A consumer pins a full commit SHA, with the version in a comment. It moves to a new version with a pull request of its own.
- Every step that publishes gets its permissions from the calling repository.
