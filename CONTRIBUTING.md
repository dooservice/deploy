# Contributing

## Before you start

- **Pull requests from outside contributors are not accepted for now.** Only maintainers
  push to this repository, and every change to `main` goes through them.
- **When contributions open**, every contributor signs the
  [Contributor License Agreement](CLA.md) before a pull request is reviewed. A pull request
  from someone who has not signed it is closed without review.
- **Bugs and ideas**: write to <support@dooservice.sh> with what you ran, what you
  expected and what happened.
- **Vulnerabilities**: see [SECURITY.md](SECURITY.md).

## Making a change

- Keep each pull request to one change.
- Shell scripts pass `bash -n` and `shellcheck`, start with `set -euo pipefail`, and say at
  the top what they do and when to run them.
- Nothing specific to one installation lands here: host names, addresses and credentials
  belong in `server/.env` and `server/data/config.toml`, which are never committed.
- A change to `docker-compose.yml` is checked with `docker compose config` against a filled
  `server/.env`.

## Style

Files, comments and commit messages in English. Commit messages say what the change does,
in one line: `fix: a deploy that never becomes ready puts back the previous image too`.

## Sign your commits

Every commit must carry a `Signed-off-by` line, which says you wrote the change or have
the right to submit it under this project's license, as the
[Developer Certificate of Origin](https://developercertificate.org) describes. Add it with
`git commit -s`.

## Code of conduct

Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md). Report unacceptable
behaviour to [support@dooservice.sh](mailto:support@dooservice.sh).

## License

Contributions are licensed under the [Apache License 2.0](LICENSE), like the rest of
the repository, and under the terms of the [Contributor License Agreement](CLA.md) their
author signed.
The Dooservice name and logo are not part of the license: see [TRADEMARK.md](TRADEMARK.md).
