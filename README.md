# source

Use this package when you work across several source files at once (a compiler front end, linter or diagnostic renderer) and need positions that name their file and resolve to human-readable line and column.

Class: atom.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/source", branch: "main")`
- `.product(name: "Source", package: "source")`
- `.product(name: "Source Standard Library Integration", package: "source")`

## Products

- `Source` (library)
- `Source Standard Library Integration` (library)

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Source

- `Source` (enum)
- `Source.File` (struct)
- `Source.File.ID` (struct)
- `Source.Location` (struct)
- `Source.Manager` (struct)
- `Source.Manager.Error` (enum)
- `Source.Position` (struct)
- `Source.Range` (struct)
