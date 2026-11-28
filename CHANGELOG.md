# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-11-28

### Added

- Kanban phases `backlog → ready → in_progress → review → done`, stored in
  the existing `status` field (`open` is the backlog, `closed` is done; both
  `backlog` and `done` are accepted as aliases). Existing tickets are
  unchanged.
- Story-point estimates (1, 2, 3, 5, 8, 13): `estimate` command and
  `create --estimate`.
- Manual ordering within a phase: `rank` command and a `rank` field.
- `phase` command to move a ticket between phases; moving to `ready`
  requires an estimate unless `--force` is given.
- `board` command: one column per phase with ticket counts and point totals.
- Interactive board in the TUI (`b`): move cards between phases, reorder and
  re-estimate them, open a ticket.
- Automatic refresh in the TUI: the list and board reload when ticket files
  change on disk (e.g. edited through the CLI), via `tkx tui --refresh
  SECONDS` (default 2, `0` = off). It runs the same reload as the `r` key,
  and both keep the selection on the same ticket instead of jumping to the
  top. Ticket and edit screens are never refreshed.
- The estimate is shown in the ticket's Details pane and is editable in its
  form.
- `make install` now supports `DESTDIR`, installs the binary and man page
  under `/usr/local` by default, and no longer rebuilds when `bin/tkx`
  already exists (`make build && sudo make install`).

### Changed

- `active`, `mine --active` and the TUI's default filter include every phase
  that is not done. `ready` and `blocked` treat every unfinished phase as
  open work (the `ready` command still means "dependencies resolved", not the
  `ready` phase).
- Listings sort by rank, then priority, then id.
- The TUI board opens on the first phase that has cards instead of an
  empty backlog.
- Bumped `tui` to 0.5.2 and the `ameba` development dependency from `~> 1.6.0`
  to `~> 1.7` (1.6 no longer compiles on current Crystal); CI now runs
  Crystal 1.22.2 and builds ameba like tui.cr does. Requires Crystal
  `>= 1.19.1`.

### Fixed

- Resolved ameba 1.7 lint findings in existing code.
