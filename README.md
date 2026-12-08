# Air quality and solar yield in Phoenix

Inferential Statistics project by Mattia Calzavara and Riccardo Pesce. The analysis links daily particulate matter, irradiance, weather and AC generation in Phoenix during 2023. It estimates site-level associations with photovoltaic yield using multiple linear regression.

## Run the analysis

From the repository root, with R 4.2 or newer and a Quartz or Cairo graphics device:

```sh
Rscript analyze.R --demo results
```

This runs the workflow on seeded synthetic data. To reproduce the observed study, obtain the [Phoenix 2023 Visual Crossing export](https://www.visualcrossing.com/weather-query-builder/phoenix/us/2023-01-01/2023-12-31/) at daily resolution in US units, with the columns `datetime`, `temp`, `precip`, `cloudcover` and `conditions`. Provide the export as a local input:

```sh
Rscript analyze.R "/path/to/phoenix-weather.csv" results
```

Both commands generate a table of model coefficients and a figure. The [observed coefficients](docs/assets/coefficients.csv) and [project page](docs/index.html) are included.

## Method and results

- Join the daily inputs by date and calculate each plant's specific yield in kWh/kWp before fitting.
- Keep days with cloud cover below 10%, clear-sky irradiance above 1 kWh/m², and no rain in the weather description. Fit separate log-yield models for PM₂.₅ and PM₁₀, adjusting for clear-sky irradiance, temperature and cloud cover.
- Fit a separate exploratory model for days since at least 5 mm of rain, using all-sky irradiance and temperature as covariates.

The PM₂.₅ model used 171 days per site. A 10% increase in PM₂.₅ was associated with an estimated 0.17–0.72% lower yield across the four sites. The result is conditional on the filters and covariates. The reported intervals use conventional regression assumptions and could be sensitive to serial dependence, monitoring-site coverage and site selection.

## Data provenance

| Included input | Source and preparation |
| --- | --- |
| [PM₂.₅](data/pm25.csv), [PM₁₀](data/pm10.csv) | Daily particulate observations for the project’s West Phoenix monitoring site, reduced to date and concentration in µg/m³. [EPA AQS public-domain policy](https://www.epa.gov/outdoor-air-quality-data/do-i-need-request-permission-use-monitoring-data-and-graphics-airdata). |
| [Irradiance](data/irradiance.csv) | Date and daily all-sky and clear-sky shortwave irradiance extracted from the project’s NASA POWER Data Access Viewer export for central Phoenix in 2023, local solar time. The archived export does not specify the service version or access date. [NASA POWER referencing guide](https://power.larc.nasa.gov/docs/referencing/). |
| [Generation](data/generation.csv) | Daily AC output from the four retained public PVDAQ series. The release selects the date and daily energy columns, assigns site labels, and appends the project’s nameplate capacities. Deline et al., *Photovoltaic Data Acquisition (PVDAQ) Public Datasets*, [DOI 10.25984/1846021](https://doi.org/10.25984/1846021), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). |
| Weather export, obtained separately | The Visual Crossing download supplies temperature, cloud cover, conditions and precipitation. See the [provider’s terms](https://www.visualcrossing.com/weather-service-terms/) for raw data distribution. |

The irradiance data were obtained from the NASA Langley Research Center POWER project, funded by the NASA Earth Science Division.

## GitHub Pages

In the repository’s **Settings → Pages**, choose **Deploy from a branch**, select `main` and `/docs`, then save.
