# Release notes

One file per release: `vX.Y.Z.md`, where `X.Y.Z` is exactly the version in
`pubspec.yaml` and the tag. The publish step of
`.github/workflows/release.yml` reads the file for the tag it is building and
publishes it as the release body. It fails closed:

- no `docs/release-notes/vX.Y.Z.md` for the tag: the publish step fails, so a
  tag cannot ship without notes;
- the file has no `## ... vX.Y.Z` heading: fails;
- the file names a different version (`الإصدار v1.2.3`): fails, which is what
  stops a copied-and-not-rewritten changelog;
- `pubspec.yaml`'s version does not match the tag: fails.

The body used to live inside the workflow file. v1.8.0 shipped with v1.7.1's
notes because that block was not updated with the version, which is why it
moved here.

## Cutting a release

1. `version: X.Y.Z+N` in `pubspec.yaml`, and the same version in
   `lib/services/update_check_service.dart` (a test keeps the two in step).
2. Write `docs/release-notes/vX.Y.Z.md`, starting from the previous release's
   file: the heading names the version, then the sections that apply. The
   "which file do I pick" list and the SmartScreen warning are the same every
   time; copy them rather than retyping them.
3. Commit as `release: vX.Y.Z`, push, then tag `vX.Y.Z` on that commit and push
   the tag.
