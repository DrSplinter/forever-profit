use forever_market::{AhledgerClient, UreqHttp};

fn usage() -> ! {
    eprintln!("Usage: forever-market <market-id> <item-id>");
    eprintln!("Example: forever-market forever.pvp.horde.us 2589");
    std::process::exit(2);
}

fn main() {
    let mut arguments = std::env::args().skip(1);
    let market = arguments.next().unwrap_or_else(|| usage());
    let item_id = arguments
        .next()
        .and_then(|value| value.parse::<u64>().ok())
        .unwrap_or_else(|| usage());
    if arguments.next().is_some() {
        usage();
    }

    match AhledgerClient::new(UreqHttp).price(&market, item_id) {
        Ok(snapshot) => println!("{snapshot:#?}"),
        Err(error) => {
            eprintln!("forever-market: {error}");
            std::process::exit(1);
        }
    }
}


