# PiHole With Scheduled Blocking

As part of my [digital minimalism kick](https://mikebian.co/tag/digital-minimalism/) I wanted to automatically block websites in my home. This docker image extends the default pihole image to provide a mechanism to automatically block and allow websites based on a schedule.

It also blocks DNS over HTTPS, blocks a wider array of sites by default (porn, gambling, malware, etc), and allows alexa to work even if you schedule amazon.com to be blocked. Only `facebook.com` and `www.facebook.com` are scheduled-blocked (exact match via `=` prefix in `blocklist`); other subdomains are not. `meta.ai` keeps working because its edge CNAME is on `allowlist-regex`. `metaaivm.com` and every subdomain are allowlisted the same way, so Muse’s `hatch.metaaivm.com` gateway is not blocked when it CNAMEs to `edge-metaclaw-http.<cluster>.facebook.com`. `posthog.com` is allowlisted because the tracking list blocks that apex; its subdomains are not on the list.

## Usage

Best way to use this is via `docker-compose`. Here's an example [docker-compose.yml](./docker-compose.yml) file.

[Here's the image on docker hub.](https://hub.docker.com/r/iloveitaly/pihole-scheduled-blocking)

Mount `/etc/pihole` (and optionally `/etc/dnsmasq.d`) rather than all of `/etc`. Mounting all of `/etc` freezes `/etc/apk`, `/etc/passwd`, and other OS files across image upgrades.

### Specific DNS Servers

On a default pihole setup, Google's DNS servers are used. This is fine for most people, but google's DNS does *not* have the same
security guarantees as [quad9](https://www.quad9.net/service/service-addresses-and-features). Specifically, [your IP address could leak](https://www.dnsleaktest.com) and this can
impact your IP reputation especially if you attempting to run scraping operations from your home network.

This build uses quad9 to avoid these issues.

### Manual Override

In some scenarios, the block/allow scripts may glitch out and leave your blocking in an undesired state. Here's how to manually run a command to fix this:

```shell
docker compose exec pihole ./allow.sh
```

## Customization

* You can override the `blocklist` file
* You can override the `whitelist` file
* Check out the ENV definitions in the Dockerfile to customize the cron schedule

### Scheduled Scripts

The container includes three scheduled scripts:

1. **Block Script** (`BLOCK_TIME`): Blocks domains listed in the `blocklist` file (default: 8pm daily)
2. **Allow Script** (`ALLOW_TIME`): Allows domains listed in the `blocklist` file (default: 8am daily)
3. **Enable Blocking Script** (`ENABLE_BLOCKING_TIME`): Re-enables Pi-hole blocking globally (default: midnight daily)

The enable blocking script is helpful if you disable Pi-hole blocking completely for testing a website and forget to re-enable it. It will automatically re-enable blocking at the scheduled time.

### Disable Blocking menu

The web admin sidebar no longer offers **Indefinitely** under **Disable Blocking**. The other choices stay: 10 seconds, 30 seconds, 5 minutes, and Custom time.

Custom time of 0 is the same request as Indefinitely (`POST /api/dns/blocking` with `timer: null`). The patched admin script refuses a missing, zero, or negative duration, so that field cannot turn blocking off with no timer.

The change is applied with `patch --fuzz=0` while the image builds, against the web files shipped in `pihole/pihole:latest` (`/var/www/html/admin/scripts/lua/sidebar.lp` and `scripts/js/footer.js`; web interface v6.6.1 in Pi-hole Docker 2026.11.0). If those lines change upstream, the image build fails instead of quietly keeping Indefinitely.

`pihole disable` with no duration, and a direct API call with `timer: null`, still disable blocking with no timer. That API is implemented in the `pihole-FTL` binary. The midnight `enable-blocking.sh` job turns blocking back on if it was left off.

### Inspecting DNS Server Choices


```
Sep 19 07:43:18 dnsmasq[264]: started, version pi-hole-v2.90+1 cachesize 10000
Sep 19 07:43:18 dnsmasq[264]: compile time options: IPv6 GNU-getopt no-DBus no-UBus no-i18n IDN DHCP DHCPv6 Lua TFTP no-conntrack ipset no-nftset auth cryptohash DNSSEC loop-detect inotify dumpfile
Sep 19 07:43:18 dnsmasq[264]: using nameserver 8.8.8.8#53
Sep 19 07:43:18 dnsmasq[264]: using nameserver 1.0.0.1#53
Sep 19 07:43:18 dnsmasq[264]: using nameserver 2606:4700:4700::1001#53
Sep 19 07:43:18 dnsmasq[264]: using nameserver 9.9.9.9#53
Sep 19 07:43:18 dnsmasq[264]: using nameserver 2620:fe::fe#53
```

## Development

Some helpful commands are included in the Dockerfile. Most of the magic happens in `install.sh`
