# Release archive

Release packages are immutable snapshots. Do not overwrite a previously issued release directory with modified source or documentation.

Each release directory should include:
- Original ZIP package.
- Extracted source tree, preserving its directory structure.
- Release manifest with ZIP, source-tree and package-tree SHA-256 values.
- Compile transcripts, native-test output and platform/compiler build numbers when available.
- Compiled EX5 files only when a genuine native MetaEditor build exists and the binary hash is recorded.

Never fabricate an EX5, rename an MQ5 file to EX5, or claim a source ZIP contains a binary that is absent. Keep any later build in a new release directory.
