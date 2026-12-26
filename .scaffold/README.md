# Template infrastructure

This directory holds the tools, tests and documentation for the Scaffold template itself. It's for Scaffold maintainers. `install.sh` deletes the whole directory when it initializes a project, so generated projects don't include it.

The directory holds the following:

- [`CLAUDE.md`](CLAUDE.md): the maintenance guide for the template architecture, the `install.sh` token system and the test and fixture workflow
- [`assets`](assets): the `update-assets.php` terminal recorder, the `gh` and `git` stand-ins it records with, and the `install.svg`, `install-github.svg` and `github.svg` walkthroughs it generates
- [`docs`](docs): the source of the Docusaurus site published at getscaffold.dev
- [`installer`](installer): `verify-release.sh`, which checks the signature and the checksum of a released `install.sh`
- [`migrations`](migrations): the steps that `install.sh update` prints for a release, 1 file per version
- [`skills`](skills): 2 AI agent skills. Agents download `update-consumer-scaffold` from this template's GitHub repository to update a generated project. Maintainers run `update-scaffold-dependencies` to move the template's own dependencies to their latest versions.
- [`tests`](tests): the PHPUnit suite for the template, the BATS unit tests for `install.sh` and `verify-release.sh`, and the [`playground`](tests/playground) scripts for manual runs against real GitHub repositories
- [`THREAT-MODEL.md`](THREAT-MODEL.md): the assets, attack surfaces and invariants that a security review checks
