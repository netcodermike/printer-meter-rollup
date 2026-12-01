# Printer Meter Rollup

Sum dated device counter changes and flag resets or missing series using synthetic monthly readings.

![Output from the bundled sample run](docs/demo.webp)

## Run

Use PowerShell 7 or newer.

```sh
pwsh -NoProfile -File app.ps1 sample.json
```

Use a list of expected printers and one cumulative reading per printer and month. Select the first and last month to audit. Only consecutive readings with a nondecreasing counter contribute to verified usage. Missing readings and resets prevent the program from assigning pages to an ambiguous interval.

Run `python check.py` with Python 3.11 or newer to verify the sample and validation behavior.
