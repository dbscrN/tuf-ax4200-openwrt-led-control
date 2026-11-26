# LED control for ASUS TUF-AX4200 on OpenWrt

I wanted my router to stop lighting up the room at night. Turning everything
off from LuCI didn't really work: the power LED comes back on by itself after
boot, and the LAN port LEDs aren't visible in OpenWrt at all. After some
digging I ended up with a small service, `ledctl`, that controls every LED on
the router from one config file.

You can switch everything off, turn some LEDs back on, or do what I did:
everything is off, and the LAN port LEDs light up for 30 seconds after boot
and when you plug in a cable. That way you can see a device has connected,
and then it goes dark again.

## The LEDs

| LED | Driven by | Name in OpenWrt |
|---|---|---|
| Power | GPIO | `white:system` |
| WAN white | WAN PHY (MaxLinear GPY211) | `mdio-bus:06:white:wan` |
| WAN red | GPIO | `red:wan` |
| Wi‑Fi 2.4 / 5 GHz | GPIO | `white:wlan24`, `white:wlan5` |
| 4 LAN ports | MT7531 switch | not there at all |

## Why the usual ways don't work

**rc.local.** It turns the power LED off, but right after it
`/etc/init.d/done` runs and sets the LED to the "boot finished" state, so
it's back on. Rules in `/etc/config/system` do work though, because they are
applied by `/etc/init.d/led`, which starts after `done` (S96 after S95).

**LuCI.** The LAN port LEDs just aren't on the LED page. On OpenWrt 25.12
they aren't described in the device tree, the switch handles them on its own.

## How the LAN LEDs are turned off

The MT7531 switch has one register for all port LEDs: MMD `0x1f`, register
`0x21`. You can write it with `mdio` from the `mdio-tools` package:

```sh
mdio mt7530-0 mmd 0:31 0x21 0x0008   # off
mdio mt7530-0 mmd 0:31 0x21 0x8009   # on (default)
```

These values aren't random. I unpacked the official ASUS firmware
(3.0.0.4.388_34157) and looked at how its "turn off all LEDs" mode works.
`libshared.so` has a `set_mt7531_led_onoff()` function that uses `mii_mgr`
to write `0x8` to the same register `0x21` to turn them off and `0x8009` to
turn them back on. The same command was found earlier for the Linksys E8450
in [this forum thread](https://forum.openwrt.org/t/linksys-e8450-mt7531-disable-ethernet-port-leds-via-mdio/251486).

One catch: the switch driver sets the register back to `0x8009` on every
boot. So the service writes it after start and then checks every 5 seconds
that nothing changed it.

## Install

On the router, as root:

```sh
cd /tmp
wget -O led.tar.gz https://github.com/dbscrN/tuf-ax4200-openwrt-led-control/archive/refs/heads/main.tar.gz
tar xzf led.tar.gz
sh tuf-ax4200-openwrt-led-control-main/install.sh
```

The script installs `mdio-tools`, copies the service and the config and
enables it at boot. If you already have a config it leaves it alone, so it's
fine to run it again.

## Config

Everything is in `/etc/config/ledctl`. After editing run:

```sh
/etc/init.d/ledctl reload
```

Regular LEDs (`config led`), option `mode`:

- `off` - always off
- `on` - always on
- `default` - leave it to OpenWrt (fully back after a reboot)
- `netdev` - blinks on traffic, also needs `option dev`, e.g. `eth1`
- or any kernel trigger: `heartbeat`, `timer` etc.

LAN ports (`config lan`):

- `off` - always off
- `on` - always on, like stock
- `flash` - on for `hold` seconds after boot and when a cable is plugged in, then off

The default is my setup: everything `off`, LAN `flash` for 30 seconds.

For example, keep the power LED and make WAN blink on traffic:

```sh
uci set ledctl.power.mode='on'
uci set ledctl.wan.mode='netdev'
uci set ledctl.wan.dev='eth1'
uci commit ledctl
/etc/init.d/ledctl reload
```

Or keep the LAN LEDs on for a minute:

```sh
uci set ledctl.lan.hold='60'
uci commit ledctl
/etc/init.d/ledctl reload
```

While the LAN LEDs are on they work as usual: a port with a link is lit and
blinks on traffic. The register is shared by all ports, so you can't control
them one by one, only all together.

## Uninstall

```sh
sh tuf-ax4200-openwrt-led-control-main/uninstall.sh
```

Removes the service and the rules, the LAN LEDs come back on. The power LED
comes back after a reboot. The config is moved to `/tmp/ledctl.config.bak`
just in case.

## Firmware upgrades

The service and the config survive `sysupgrade`, the install script adds
them to `/etc/sysupgrade.conf`. But `mdio-tools` isn't in the default image:

- with owut / Attended Sysupgrade it gets into the image by itself since it's installed
- if you build the image yourself (Firmware Selector, ImageBuilder), add `mdio-tools` to the package list
- if you flash the stock image, just run `install.sh` again afterwards

Without `mdio-tools` the regular LEDs still go off, only the LAN ports won't.

## What it can't do

- While the bootloader and early boot run, the power LED blinks for a few
  seconds. That's before the service starts, nothing to do about it.
- With everything off you can't see that the router is in failsafe or
  being flashed. Check if the Wi‑Fi shows up or ping `192.168.1.1`.

## Tested on

ASUS TUF-AX4200 (non-Q), OpenWrt 25.12.6.
