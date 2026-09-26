# Weather CLI

Shows the current weather and a 1-7 day forecast for any city, using the free [Open-Meteo](https://open-meteo.com) API (no account or API key needed).

## Concepts shown

- `Invoke-RestMethod` for REST APIs (JSON is converted to objects automatically)
- building a safe query string with `[uri]::EscapeDataString`
- `InvariantCulture` so URLs use `.` as the decimal separator on every PC
- navigating nested JSON and parallel arrays
- a hashtable lookup table for weather codes
- `[ValidateRange()]`, a positional parameter and a `[switch]`
- friendly handling of network errors

## Run

From this folder:

```powershell
.\weather.ps1 Manila
.\weather.ps1 -City "New York" -Days 5 -Fahrenheit
```

## Sample output

```
Manila, National Capital Region, Philippines
Lat 14.60, Lon 120.98 - local time 2026-09-26 22:00

  Now       : Overcast
  Temp      : 28.0 C (feels like 34.0 C)
  Humidity  : 83%
  Wind      : 4.3 km/h

3-day forecast:

Day        Weather       High Low  Rain %
---        -------       ---- ---  ------
Sat 26 Sep Light drizzle 32 C 25 C     56
Sun 27 Sep Light drizzle 33 C 26 C     27
Mon 28 Sep Drizzle       33 C 26 C     73
```

Needs an internet connection.
