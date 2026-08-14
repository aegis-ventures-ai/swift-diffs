# Logic fixtures

These checked-in inputs cover accepted Git/unified patches, rejected patch
structures, Unicode, line endings, file status, metadata, multiple hunks, and
an old/new comparison. `empty-hunk.patch` covers a valid zero-line hunk, and
`combining.patch` keeps a combining-mark context line beside an emoji change.
`crlf-byte.patch` is marked as a non-text fixture so its CRLF bytes remain
available to the parser test.
`rename-only.patch` covers a metadata-only path change without a text hunk.
`git-binary-payload.patch` covers a Git binary payload line that begins with a
diff-like prefix.
`basic.expected.json` is a semantic expectation: it records rows, line
numbers, and source text without serializing platform objects or incidental
storage.

Keep future expectations semantic. UTF-16 ranges may be asserted in tests, but
also record the changed substring so an incorrect boundary is diagnosable.
