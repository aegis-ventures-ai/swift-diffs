# Releasing Swift Diffs

Swift Package Manager reads the package version from the Git tag. The source
does not contain a separate version constant.

## Prepare the release

1. Replace `Unreleased` in `CHANGELOG.md` with the release date.
2. Confirm that the repository visibility and Apache License 2.0 distribution
   are intended for the release.
3. Run the local release checks:

   ```bash
   ./Scripts/check-setup.sh
   git diff --check
   ```

4. Confirm that required AppKit and UI checks have the intended result for the
   release decision.
5. Commit the release changes and verify that the worktree is clean.

## Tag and publish

Create an annotated semantic-version tag from the release commit:

```bash
git tag -a v1.0.0 -m "Swift Diffs 1.0.0"
git push origin main
git push origin v1.0.0
```

Wait for the tag-triggered `Swift package` workflow to pass, then create the
GitHub release from the prepared notes:

```bash
gh release create v1.0.0 \
  --title "Swift Diffs 1.0.0" \
  --notes-file CHANGELOG.md \
  --verify-tag
```

The release tag and GitHub release must point to the same commit.

## Check the published package

Resolve `1.0.0` from a clean consumer package and compile the README example.
Record any release-only failure before announcing the version.
