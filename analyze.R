# Fit site-specific models of daily photovoltaic yield using base R.
read_daily <- function(path, required) {
  data <- read.csv(path, na.strings = c("", "NA", "-999"))
  names_missing <- setdiff(required, names(data))
  if (length(names_missing)) stop("Missing columns in ", path, ": ", toString(names_missing))
  data <- data[required]
  data$date <- as.Date(data$date)
  if (anyNA(data$date)) stop("Missing or invalid date in ", path)
  identity <- if ("site" %in% required) data[c("date", "site")] else data$date
  if (anyDuplicated(identity)) stop("Duplicate observation in ", path)
  data
}

load_weather <- function(path) {
  weather <- read.csv(path, na.strings = c("", "NA", "-999"))
  weather <- weather[c("datetime", "temp", "precip", "cloudcover", "conditions")]
  names(weather) <- c("date", "temperature_c", "rain_mm", "cloud_pct", "conditions")
  weather$date <- as.Date(weather$date)
  if (anyNA(weather$date) || anyDuplicated(weather$date)) stop("Invalid or duplicate weather date")
  weather$temperature_c <- (weather$temperature_c - 32) * 5 / 9
  weather$rain_mm <- weather$rain_mm * 25.4
  weather
}

rain_lag <- function(date, rain) {
  last_rain <- as.Date(NA)
  lag <- rep(NA_real_, length(date))
  for (i in seq_along(date)) {
    if (is.na(rain[i]) || (i > 1L && date[i] - date[i - 1L] != 1L)) last_rain <- as.Date(NA)
    if (!is.na(rain[i]) && rain[i] >= 5) last_rain <- date[i]
    lag[i] <- as.numeric(date[i] - last_rain)
  }
  lag
}

demo_data <- function() {
  set.seed(348)
  date <- seq(as.Date("2023-01-01"), by = "day", length.out = 365)
  n <- length(date)
  season <- sin(2 * pi * seq_len(n) / n - 1)
  cloud_pct <- runif(n, 0, 25)
  rain_mm <- ifelse(cloud_pct > 19, rexp(n, 0.13), 0)
  clear_sky <- 5 + 2 * season + runif(n)
  climate <- data.frame(
    date, clear_sky, cloud_pct, rain_mm, temperature_c = 24 + 8 * season + rnorm(n, 0, 4),
    ghi = clear_sky * (1 - 0.012 * cloud_pct), pm25 = rlnorm(n, 2.8, 0.6),
    conditions = ifelse(rain_mm > 0, "Rain", "Clear")
  )
  climate$pm10 <- 2 * climate$pm25 + rlnorm(n, 2.2, 0.6)
  rows <- lapply(1:4, function(site) {
    yield <- climate$ghi * exp(-0.02 * site * log(climate$pm25) -
                                0.006 * climate$temperature_c + rnorm(n, 0, 0.05))
    data.frame(date, site = paste("Demo", site), energy_kwh = yield * 12, capacity_kwp = 12)
  })
  list(climate = climate, plants = do.call(rbind, rows))
}

load_data <- function(weather_path) {
  inputs <- list(
    read_daily("data/irradiance.csv", c("date", "ghi", "clear_sky")),
    read_daily("data/pm25.csv", c("date", "pm25")),
    read_daily("data/pm10.csv", c("date", "pm10"))
  )
  climate <- Reduce(function(a, b) merge(a, b, by = "date", all.x = TRUE),
                    c(list(load_weather(weather_path)), inputs))
  plants <- read_daily("data/generation.csv", c("date", "site", "energy_kwh", "capacity_kwp"))
  list(climate = climate, plants = plants)
}

fit_site <- function(data, formula, term, positive) {
  for (column in positive) data <- data[is.finite(data[[column]]) & data[[column]] > 0, ]
  fit <- lm(formula, data = data)
  tab <- coef(summary(fit))
  if (!(term %in% rownames(tab)) || df.residual(fit) < 1L) {
    stop("Insufficient complete observations for ", unique(data$site), " and ", term)
  }
  interval <- confint(fit, term)
  data.frame(site = data$site[1L], term = term, days = nobs(fit),
             estimate = tab[term, "Estimate"], low = interval[1L], high = interval[2L],
             adjusted_r2 = summary(fit)$adj.r.squared)
}

run_analysis <- function(inputs) {
  climate <- inputs$climate[order(inputs$climate$date), ]
  climate$days_since_rain <- rain_lag(climate$date, climate$rain_mm)
  climate <- subset(climate, cloud_pct >= 0 & cloud_pct < 10 & clear_sky > 1 &
                     !is.na(conditions) & !grepl("rain", conditions, ignore.case = TRUE))
  data <- merge(inputs$plants, climate, by = "date")
  data <- subset(data, capacity_kwp > 0 & energy_kwh > 0)
  data$yield <- data$energy_kwh / data$capacity_kwp

  fits <- lapply(split(data, data$site), function(site) {
    rbind(
      fit_site(site, log(yield) ~ log(clear_sky) + temperature_c + log(pm25) + log1p(cloud_pct),
               "log(pm25)", "pm25"),
      fit_site(site, log(yield) ~ log(clear_sky) + temperature_c + log(pm10) + log1p(cloud_pct),
               "log(pm10)", "pm10"),
      fit_site(site, log(yield) ~ log(ghi) + temperature_c + days_since_rain,
               "days_since_rain", "ghi")
    )
  })
  if (!length(fits)) stop("No eligible plant observations")
  do.call(rbind, fits)
}

draw_effects <- function(results, path, is_demo) {
  effects <- subset(results, term == "log(pm25)")
  percent <- function(beta) 100 * expm1(beta * log(1.1))
  device <- if (capabilities("aqua")) "quartz" else "cairo"
  png(path, width = 1280, height = 560, res = 146, type = device, bg = "#fffdfa")
  on.exit(dev.off())
  par(mar = c(4, 6, 2, 2), fg = "#18312a", col.axis = "#355149", col.lab = "#18312a",
      family = "sans", bty = "n", las = 1)
  y <- rev(seq_len(nrow(effects)))
  plot(percent(effects$estimate), y, xlim = range(0, percent(effects$low), percent(effects$high)),
       ylim = c(0.5, max(y) + 0.5), yaxt = "n", ylab = "", xlab = "Estimated change in daily yield (%)",
       type = "n")
  abline(v = 0, lty = 2, col = "#9caea6")
  segments(percent(effects$low), y, percent(effects$high), y, lwd = 2, col = "#147460")
  points(percent(effects$estimate), y, pch = 19, cex = 1.4, col = "#147460")
  axis(2, at = y, labels = effects$site, tick = FALSE)
  title(if (is_demo) "Synthetic example" else "Phoenix, 2023", adj = 0, col.main = "#18312a")
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L) stop("Usage: Rscript analyze.R --demo|WEATHER.csv OUTPUT_DIRECTORY")
is_demo <- args[1L] == "--demo"
results <- run_analysis(if (is_demo) demo_data() else load_data(args[1L]))
dir.create(args[2L], showWarnings = FALSE, recursive = TRUE)
write.csv(results, file.path(args[2L], "coefficients.csv"), row.names = FALSE)
draw_effects(results, file.path(args[2L], "pm25-effects.png"), is_demo)
print(results, row.names = FALSE)
