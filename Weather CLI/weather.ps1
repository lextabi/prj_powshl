<#
.SYNOPSIS
    Weather CLI - shows the current weather and a short forecast for any city.

.DESCRIPTION
    Calls the free Open-Meteo API (no account or API key needed):
      1. the geocoding API turns a city name into latitude/longitude
      2. the forecast API returns current conditions and a daily forecast
    Invoke-RestMethod turns the JSON answer into PowerShell objects for us.

    Concepts shown:
      - Invoke-RestMethod for calling a REST API
      - building a query string safely with [uri]::EscapeDataString
      - formatting numbers with InvariantCulture so URLs are correct on any PC
      - navigating nested JSON objects and parallel arrays
      - a hashtable as a lookup table (weather code -> description)
      - [ValidateRange()] and a [switch] parameter
      - friendly error handling for network problems

.PARAMETER City
    The city to look up. You are asked for one if it is left out.

.PARAMETER Days
    How many days of forecast to show (1-7).

.PARAMETER Fahrenheit
    Show temperatures in Fahrenheit instead of Celsius.

.EXAMPLE
    .\weather.ps1 Manila
.EXAMPLE
    .\weather.ps1 -City "New York" -Days 5 -Fahrenheit
#>

param(
    [Parameter(Position = 0)]
    [string]$City,
    [ValidateRange(1, 7)]
    [int]$Days = 3,
    [switch]$Fahrenheit
)

# Open-Meteo uses the standard WMO weather codes. This hashtable translates them to words.
$WeatherCodes = @{
    0 = 'Clear sky'; 1 = 'Mainly clear'; 2 = 'Partly cloudy'; 3 = 'Overcast'
    45 = 'Fog'; 48 = 'Freezing fog'
    51 = 'Light drizzle'; 53 = 'Drizzle'; 55 = 'Heavy drizzle'
    61 = 'Light rain'; 63 = 'Rain'; 65 = 'Heavy rain'
    71 = 'Light snow'; 73 = 'Snow'; 75 = 'Heavy snow'
    80 = 'Rain showers'; 81 = 'Heavy showers'; 82 = 'Violent showers'
    95 = 'Thunderstorm'; 96 = 'Thunderstorm with hail'; 99 = 'Severe thunderstorm'
}

# Get-WeatherText looks up a code, with a fallback for codes not in the table.
function Get-WeatherText {
    param([int]$Code)
    if ($WeatherCodes.ContainsKey($Code)) { return $WeatherCodes[$Code] }
    return "Code $Code"
}

# ConvertTo-QueryString turns a hashtable into  key=value&key=value  for a URL.
function ConvertTo-QueryString {
    param([hashtable]$Parameters)
    $pairs = foreach ($key in $Parameters.Keys) {
        $value = $Parameters[$key]
        # Numbers must use a dot as the decimal separator in URLs. Some PCs (for example
        # German or French settings) would write 14,5 instead, so we force InvariantCulture.
        if ($value -is [double]) { $value = $value.ToString([cultureinfo]::InvariantCulture) }
        # EscapeDataString encodes spaces and special characters: 'New York' -> 'New%20York'.
        '{0}={1}' -f $key, [uri]::EscapeDataString([string]$value)
    }
    return $pairs -join '&'
}

# ---- Main program ----
Write-Host '=== Weather CLI ===' -ForegroundColor Cyan
if (-not $City) { $City = Read-Host 'City' }
if ([string]::IsNullOrWhiteSpace($City)) {
    Write-Host 'No city given.' -ForegroundColor Yellow
    return
}

# Windows PowerShell 5.1 may not use TLS 1.2 by default. HTTPS APIs need it.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

try {
    # --- Step 1: city name -> coordinates ---
    $geoQuery = ConvertTo-QueryString @{ name = $City.Trim(); count = 1; language = 'en'; format = 'json' }
    # Invoke-RestMethod downloads the JSON AND converts it into objects in one step.
    $geo = Invoke-RestMethod -Uri "https://geocoding-api.open-meteo.com/v1/search?$geoQuery" -TimeoutSec 15

    # If nothing matched, the response has no 'results' property at all.
    if (-not $geo.results) {
        Write-Host "Could not find a place called '$City'." -ForegroundColor Yellow
        return
    }
    $place = $geo.results[0]
    # Some places have no region (admin1), so only add the parts that exist.
    $placeName = (@($place.name, $place.admin1, $place.country) | Where-Object { $_ }) -join ', '

    # --- Step 2: coordinates -> weather ---
    $unit = if ($Fahrenheit) { 'fahrenheit' } else { 'celsius' }
    $symbol = if ($Fahrenheit) { 'F' } else { 'C' }
    $forecastQuery = ConvertTo-QueryString @{
        latitude         = [double]$place.latitude
        longitude        = [double]$place.longitude
        current          = 'temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code'
        daily            = 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max'
        temperature_unit = $unit
        timezone         = 'auto'
        forecast_days    = $Days
    }
    $weather = Invoke-RestMethod -Uri "https://api.open-meteo.com/v1/forecast?$forecastQuery" -TimeoutSec 15
}
catch {
    # Network problems (no internet, DNS failure, timeout) end up here.
    Write-Host "Could not reach the weather service: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# --- Step 3: show the results ---
# JSON objects become nested PowerShell objects, so we use dots to reach inside.
$now = $weather.current
Write-Host "`n$placeName" -ForegroundColor White
Write-Host ('Lat {0:N2}, Lon {1:N2} - local time {2}' -f $place.latitude, $place.longitude, $now.time.Replace('T', ' '))
Write-Host ''
Write-Host ('  Now       : {0}' -f (Get-WeatherText $now.weather_code)) -ForegroundColor Green
Write-Host ('  Temp      : {0:N1} {1} (feels like {2:N1} {1})' -f $now.temperature_2m, $symbol, $now.apparent_temperature)
Write-Host ('  Humidity  : {0}%' -f $now.relative_humidity_2m)
Write-Host ('  Wind      : {0:N1} km/h' -f $now.wind_speed_10m)

# The daily forecast arrives as parallel arrays: time[0] goes with temperature_2m_max[0], etc.
# A for loop with one index walks them all together and builds one object per day.
$daily = $weather.daily
$forecast = for ($i = 0; $i -lt $daily.time.Count; $i++) {
    [PSCustomObject]@{
        # The API sends dates as text 'yyyy-MM-dd'; casting to [datetime] lets us format them.
        Day       = ([datetime]$daily.time[$i]).ToString('ddd dd MMM')
        Weather   = Get-WeatherText $daily.weather_code[$i]
        High      = '{0:N0} {1}' -f $daily.temperature_2m_max[$i], $symbol
        Low       = '{0:N0} {1}' -f $daily.temperature_2m_min[$i], $symbol
        'Rain %'  = $daily.precipitation_probability_max[$i]
    }
}

Write-Host "`n$Days-day forecast:"
$forecast | Format-Table -AutoSize | Out-Host
Write-Host 'Weather data by Open-Meteo.com' -ForegroundColor DarkGray
