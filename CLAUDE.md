# restage

## Language

Write everything in this repository in English: commit messages, pull request titles and bodies,
code comments, docs, CI and Homebrew files, and test descriptions.

Korean belongs only where Korean users read it:

- `Sources/RestageKit/Resources/ko.lproj/` values (the app's Korean UI)
- `README.ko.md`
- the `ko="..."` messages in `install.sh` and the Korean `InfoPlist.strings` in `scripts/make-app.sh`
- Korean strings that tests use as input data or expected values

When English text that has a Korean counterpart changes, update the Korean one in the same commit.
