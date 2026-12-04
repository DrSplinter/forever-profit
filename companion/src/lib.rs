//! Functional core for the external-market proof of concept.
//!
//! The HTTP client is deliberately kept behind [`HttpGet`].  Parsing and
//! normalization take only explicit inputs and have no clock, filesystem or
//! network dependency.

use serde::Deserialize;
use std::fmt;
use time::format_description::well_known::Rfc3339;
use time::OffsetDateTime;

pub const SCHEMA_VERSION: u32 = 1;

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Item {
    pub id: u64,
    pub name: String,
    pub quality: Option<String>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct CurrentQuote {
    /// Provider time in RFC 3339. It is not replaced with the local clock.
    pub observed_at: String,
    pub source: Option<String>,
    /// Copper per item. `None` means the provider did not report it.
    pub min_buyout: Option<u64>,
    pub median: Option<u64>,
    /// Number of listed items, not a confirmed sale count.
    pub quantity: Option<u64>,
    pub auctions: Option<u64>,
    pub median_7d: Option<u64>,
    pub median_30d: Option<u64>,
    pub median_90d: Option<u64>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct HistoryPoint {
    pub observed_at: String,
    pub min_buyout: Option<u64>,
    pub median: Option<u64>,
    pub p25: Option<u64>,
    pub p75: Option<u64>,
    pub quantity: Option<u64>,
    pub auctions: Option<u64>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct SalesEstimate {
    /// This is a provider estimate, never a confirmed player sale.
    pub estimated_per_day: Option<String>,
    pub window_days: Option<u64>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct MarketSnapshot {
    pub schema_version: u32,
    pub provider: &'static str,
    pub market: String,
    pub item: Item,
    /// `None` is an explicit no-current-quote state, not a zero price.
    pub current: Option<CurrentQuote>,
    pub history: Vec<HistoryPoint>,
    pub sales_estimate: Option<SalesEstimate>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Market {
    pub id: String,
    pub game: String,
    pub ruleset: String,
    pub faction: String,
    pub region: String,
    pub label: String,
}

#[derive(Debug)]
pub enum Error {
    Json(serde_json::Error),
    Transport(String),
    InvalidTimestamp { field: &'static str, value: String },
    MarketMismatch { expected: String, actual: String },
}

impl fmt::Display for Error {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Json(error) => write!(formatter, "invalid provider JSON: {error}"),
            Self::Transport(error) => write!(formatter, "HTTP request failed: {error}"),
            Self::InvalidTimestamp { field, value } => {
                write!(formatter, "invalid {field} timestamp: {value}")
            }
            Self::MarketMismatch { expected, actual } => {
                write!(formatter, "provider market {actual} did not match requested market {expected}")
            }
        }
    }
}

impl std::error::Error for Error {}

impl From<serde_json::Error> for Error {
    fn from(error: serde_json::Error) -> Self {
        Self::Json(error)
    }
}

#[derive(Deserialize)]
struct MarketsResponse {
    markets: Vec<WireMarket>,
}

#[derive(Deserialize)]
struct WireMarket {
    id: String,
    game: String,
    ruleset: String,
    faction: String,
    region: String,
    label: String,
}

#[derive(Deserialize)]
struct PriceResponse {
    market: String,
    item: WireItem,
    latest: Option<WireLatest>,
    #[serde(default)]
    series: Vec<WireHistoryPoint>,
    #[serde(default)]
    sales: Option<WireSalesEstimate>,
}

#[derive(Deserialize)]
struct WireItem {
    id: u64,
    name: String,
    #[serde(default)]
    quality: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct WireLatest {
    observed_at: String,
    #[serde(default)]
    source: Option<String>,
    #[serde(default)]
    min_buyout: Option<u64>,
    #[serde(default)]
    median: Option<u64>,
    #[serde(default)]
    quantity: Option<u64>,
    #[serde(default)]
    auctions: Option<u64>,
    #[serde(default)]
    median_7d: Option<u64>,
    #[serde(default)]
    median_30d: Option<u64>,
    #[serde(default)]
    median_90d: Option<u64>,
}

#[derive(Deserialize)]
struct WireHistoryPoint {
    t: String,
    #[serde(default)]
    min: Option<u64>,
    #[serde(default)]
    median: Option<u64>,
    #[serde(default)]
    p25: Option<u64>,
    #[serde(default)]
    p75: Option<u64>,
    #[serde(default)]
    quantity: Option<u64>,
    #[serde(default)]
    auctions: Option<u64>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct WireSalesEstimate {
    #[serde(default)]
    estimated_per_day: Option<serde_json::Value>,
    #[serde(default)]
    window_days: Option<u64>,
}

fn validate_timestamp(field: &'static str, value: &str) -> Result<(), Error> {
    OffsetDateTime::parse(value, &Rfc3339).map_err(|_| Error::InvalidTimestamp {
        field,
        value: value.to_owned(),
    })?;
    Ok(())
}

fn optional_number(value: Option<serde_json::Value>) -> Option<String> {
    value.and_then(|number| match number {
        serde_json::Value::Number(number) => Some(number.to_string()),
        _ => None,
    })
}

/// Purely normalize AHledger's documented price response.
pub fn normalize_price(expected_market: &str, body: &str) -> Result<MarketSnapshot, Error> {
    let response: PriceResponse = serde_json::from_str(body)?;
    if response.market != expected_market {
        return Err(Error::MarketMismatch {
            expected: expected_market.to_owned(),
            actual: response.market,
        });
    }

    let current = response
        .latest
        .map(|latest| {
            validate_timestamp("latest.observedAt", &latest.observed_at)?;
            Ok(CurrentQuote {
                observed_at: latest.observed_at,
                source: latest.source,
                min_buyout: latest.min_buyout,
                median: latest.median,
                quantity: latest.quantity,
                auctions: latest.auctions,
                median_7d: latest.median_7d,
                median_30d: latest.median_30d,
                median_90d: latest.median_90d,
            })
        })
        .transpose()?;

    let history = response
        .series
        .into_iter()
        .map(|point| {
            validate_timestamp("series.t", &point.t)?;
            Ok(HistoryPoint {
                observed_at: point.t,
                min_buyout: point.min,
                median: point.median,
                p25: point.p25,
                p75: point.p75,
                quantity: point.quantity,
                auctions: point.auctions,
            })
        })
        .collect::<Result<Vec<_>, Error>>()?;

    let sales_estimate = response.sales.map(|sales| SalesEstimate {
        estimated_per_day: optional_number(sales.estimated_per_day),
        window_days: sales.window_days,
    });

    Ok(MarketSnapshot {
        schema_version: SCHEMA_VERSION,
        provider: "ahledger",
        market: expected_market.to_owned(),
        item: Item {
            id: response.item.id,
            name: response.item.name,
            quality: response.item.quality,
        },
        current,
        history,
        sales_estimate,
    })
}

/// Purely normalize the provider's market list.
pub fn normalize_markets(body: &str) -> Result<Vec<Market>, Error> {
    let response: MarketsResponse = serde_json::from_str(body)?;
    Ok(response
        .markets
        .into_iter()
        .map(|market| Market {
            id: market.id,
            game: market.game,
            ruleset: market.ruleset,
            faction: market.faction,
            region: market.region,
            label: market.label,
        })
        .collect())
}

pub trait HttpGet {
    fn get(&self, url: &str) -> Result<String, Error>;
}

pub struct UreqHttp;

impl HttpGet for UreqHttp {
    fn get(&self, url: &str) -> Result<String, Error> {
        ureq::get(url)
            .set("Accept", "application/json")
            .call()
            .map_err(|error| Error::Transport(error.to_string()))?
            .into_string()
            .map_err(|error| Error::Transport(error.to_string()))
    }
}

pub struct AhledgerClient<T> {
    transport: T,
    base_url: String,
}

impl<T: HttpGet> AhledgerClient<T> {
    pub fn new(transport: T) -> Self {
        Self::with_base_url(transport, "https://api.ahledger.com")
    }

    pub fn with_base_url(transport: T, base_url: &str) -> Self {
        Self {
            transport,
            base_url: base_url.trim_end_matches('/').to_owned(),
        }
    }

    pub fn markets(&self) -> Result<Vec<Market>, Error> {
        let body = self.transport.get(&format!("{}/v1/markets", self.base_url))?;
        normalize_markets(&body)
    }

    pub fn price(&self, market: &str, item_id: u64) -> Result<MarketSnapshot, Error> {
        let url = format!("{}/v1/prices/{market}/{item_id}?range=7d", self.base_url);
        let body = self.transport.get(&url)?;
        normalize_price(market, &body)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const CURRENT: &str = include_str!("../fixtures/current.json");
    const MISSING: &str = include_str!("../fixtures/missing-latest.json");

    #[test]
    fn preserves_current_quote_history_and_optional_sales() {
        let snapshot = normalize_price("forever.pvp.horde.us", CURRENT).unwrap();
        assert_eq!(snapshot.schema_version, 1);
        assert_eq!(snapshot.item.id, 2589);
        assert_eq!(snapshot.current.as_ref().unwrap().min_buyout, Some(18));
        assert_eq!(snapshot.current.as_ref().unwrap().quantity, Some(3420));
        assert_eq!(snapshot.history.len(), 1);
        assert_eq!(snapshot.sales_estimate.unwrap().estimated_per_day.as_deref(), Some("12.5"));
    }

    #[test]
    fn keeps_an_absent_current_quote_distinct_from_zero() {
        let snapshot = normalize_price("forever.pvp.horde.us", MISSING).unwrap();
        assert_eq!(snapshot.current, None);
        assert_eq!(snapshot.sales_estimate, None);
    }

    #[test]
    fn rejects_a_market_mismatch_and_invalid_timestamps() {
        let mismatch = normalize_price("forever.normal.alliance.us", CURRENT).unwrap_err();
        assert!(matches!(mismatch, Error::MarketMismatch { .. }));
        let invalid = CURRENT.replace("2026-11-05T14:02:11.000Z", "not-a-time");
        assert!(matches!(
            normalize_price("forever.pvp.horde.us", &invalid),
            Err(Error::InvalidTimestamp { .. })
        ));
    }

    #[test]
    fn rejects_malformed_payloads() {
        assert!(matches!(
            normalize_price("forever.pvp.horde.us", "{not json}"),
            Err(Error::Json(_))
        ));
    }
}


