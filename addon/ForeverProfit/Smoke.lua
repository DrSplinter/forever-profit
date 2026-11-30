local addonName, namespace = ...
assert(addonName == "ForeverProfit" and type(namespace) == "table",
    "ForeverProfit expected an addon name and namespace from the TOC loader")
assert(namespace.Resources and namespace.Plans, "ForeverProfit core modules did not load")

SLASH_FOREVERPROFIT1 = "/foreverprofit"
SlashCmdList.FOREVERPROFIT = function(command)
    if command == "opportunities" then
        namespace.showOpportunities()
        return
    end
    if command == "auction scan" then
        namespace.scanAuctions()
        return
    end
    if command == "auction history" then
        namespace.showAuctionHistory()
        return
    end
    if command == "plan" then
        namespace.recommend()
        return
    end
    if command == "snapshot" then
        local snapshot = namespace.captureSnapshot()
        for _, channel in ipairs({ "inventory", "buys", "recipes", "sells" }) do
            local counts = { known = 0, unknown = 0, stale = 0 }
            local reason
            for _, observation in pairs(snapshot.observations[channel]) do
                counts[observation.status] = counts[observation.status] + 1
                if observation.status == "unknown" then
                    local candidate = observation.reason or "missing_or_invalid_fields"
                    if not reason or candidate < reason then reason = candidate end
                end
            end
            print(string.format("ForeverProfit %s | known=%d | unknown=%d | stale=%d%s",
                channel, counts.known, counts.unknown, counts.stale,
                reason and (" | " .. reason) or ""))
        end
        return
    end
    local version, build, _, interface = GetBuildInfo()
    print(string.format(
        "%s loaded | version=%s | build=%s | interface=%s | lua=%s | require=%s | core=loaded",
        addonName, tostring(version), tostring(build), tostring(interface),
        tostring(_VERSION), type(require)))
end
