# Changelog

This file follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Run the full skill self-tests on pull requests to `main` and on pushes to `main`.

### Fixed

- The Rego, Python and Dafny negative self-tests now require evidence of the expected rejection. A tool failure alone no longer counts as a detected defect.
