# swag — Android console on Bazzite

A [BlueBuild](https://blue-build.org) image for an AMD gaming machine that is used
as an Android console: the machine boots straight into Android (via
[Waydroid](https://waydro.id)) on the local display, while a separate headless
GPU session runs Steam for [Sunshine](https://github.com/LizardByte/Sunshine)
game streaming.

## What the image does

**Local display: Android kiosk**

- `kiosk-provision.service` runs on first boot. It picks the regular user,
  adds it to `video`/`render`/`input`, enables linger, writes the display
  manager autologin (`/etc/plasmalogin.conf.d/`, plus `/etc/sddm.conf.d/` for
  SDDM variants), initializes Waydroid from the images baked into the image,
  and starts the container.
- The display manager autologins into `android-kiosk`, which is `cage` (a
  wlroots compositor) on the real display running `waydroid show-full-ui`.
  Android renders through mesa's gbm gralloc
  (`ro.hardware.gralloc=minigbm_gbm_mesa`), i.e. on the GPU.
- Waydroid refuses to boot if the container is missing, so the session waits for
  `waydroid-container.service` and exits if it does not come up; `Relogin=true`
  makes SDDM retry.

**Streaming: headless GPU session**

- `headless-desktop.service` (user) runs `cage` with the wlroots *headless*
  backend. It renders with EGL/GBM on the DRM render node — there is no Xvfb.
  `WLR_RENDERER_ALLOW_SOFTWARE=1` only keeps wlroots usable on hardware without
  a render node; the GPU renderer is always preferred.
- The session publishes its compositor socket, sets a 1920x1080 output and runs
  Steam Big Picture inside `gamescope --backend wayland` (cage has no XWayland
  and Steam is an X11 client; gamescope also gives the GPU-rendered FSR path).
- `sunshine-headless.service` (user) runs Sunshine from the official LizardByte
  Fedora RPM with `capture = wlr` (wlroots screencopy is the only capture backend
  that works against cage) and `encoder = vaapi` (hardware encode on the AMD GPU).

**Android app updates via BlueBuild**

The Waydroid images and the Moonlight APK are downloaded and checksum-verified at
build time (`files/scripts/bake-android-moonlight.sh`). On every session start the
baked APK's checksum is compared with the marker in
`~/.local/share/waydroid/.sideloaded-apk.sha256`; when a new image ships a newer
APK it is re-installed with `waydroid app install`. OS updates are the Android app
update channel.

## Install

```bash
# unsigned first, to get the signing keys and policy
sudo bootc switch ghcr.io/privateschoolaccount/bazzite-android-console:latest
sudo systemctl reboot

# then enforce signatures
sudo bootc switch --enforce-container-sigpolicy ghcr.io/privateschoolaccount/bazzite-android-console:latest
sudo systemctl reboot
```

The build runs daily at 06:00 UTC and on every push.

## Automatic updates

**Image pipeline (this repo).** `.github/workflows/build.yml` rebuilds
`ghcr.io/privateschoolaccount/bazzite-android-console:latest` every day at
06:00 UTC and on every push to `main` (markdown-only pushes are skipped), then
signs the result with cosign. Each successful `bluebuild` run on `main`
triggers `Generate Offline ISO` (`workflow_run`), which pulls that image,
rebuilds the offline ISO with the current installer theme, and uploads it to
GoFile (the link is printed in the upload step log, written to the workflow run
summary, and saved in the `iso-download-url` artifact). The ISO workflow can
also be started manually with `workflow_dispatch`.

**On the installed machine.** Bazzite is an image-based (bootc/ostree) system
and ships Universal Blue's `uupd`; Bazzite enables `uupd.timer` and disables
the old `rpm-ostreed-automatic.timer`. The timer fires daily at 04:00 local
time with up to 15 minutes of random delay, and `Persistent=true` makes it
catch up after the machine was off or asleep. `uupd` runs
`bootc upgrade --check` against the registry; if the image digest changed, it
pulls and stages the new image with `bootc upgrade` (it also handles Flatpak
and firmware updates). The staged deployment becomes the running system on the
next reboot.

```bash
ujust update          # trigger an update check/apply now (wraps uupd)
sudo bootc status     # see booted vs. staged image
sudo systemctl reboot # switch to the staged image
```

Android apps ride along with image updates: the new image carries a new
Moonlight APK checksum, so the next kiosk session re-sideloads it
automatically. Apps installed through the Play Store update themselves inside
Android. (The baked Waydroid system/vendor images are used when Waydroid is
first initialized; they are not hot-swapped on later image updates.)

## Verification

Images are signed with [Sigstore](https://www.sigstore.dev/)'s `cosign`:

```bash
cosign verify --key cosign.pub ghcr.io/privateschoolaccount/bazzite-android-console
```

## ISO

`build-iso.yml` builds an offline ISO from the published image with
`bluebuild generate-iso`. The installer runs in its own Fedora live
environment, so the MUI 3 (Amiga Magic User Interface 3.x: gray beveled
widgets, blue gradient title bars) theme cannot be shipped inside our container
image: the workflow packages `installer-theme/` (GTK CSS + logo) as an Anaconda
updates image (`updates.img`, a gzip cpio archive) and runs `mkksiso --updates`
on the generated ISO. That overlays `/usr/share/anaconda/anaconda-gtk.css` and
`/usr/share/anaconda/pixmaps/mui3-logo.svg` onto the live installer and adds
`inst.updates=hd:LABEL=...:/updates.img` to the boot entries. The themed ISO is
uploaded to GoFile. You can also generate one locally on a Fedora host, see the
[BlueBuild ISO docs](https://blue-build.org/how-to/generate-iso/).

## First boot

- Expect a minute or two of black screen: `kiosk-provision.service` copies the
  baked images into `/var/lib/waydroid` before the display manager starts.
  Progress is in `journalctl -u kiosk-provision`.
- `waydroid status` should then report `Session: RUNNING` and
  `Container: RUNNING`, and `waydroid prop get ro.hardware.gralloc` should say
  `minigbm_gbm_mesa` (i.e. Android is on the GPU, not SwiftShader).
- Sunshine listens on the usual 47984-47990 ports; pair from Moonlight with the
  PIN from `https://localhost:47990`. Its first-run credentials are in
  `journalctl --user -u sunshine-headless`.
- The streaming session is independent of the kiosk: `systemctl --user status
  headless-desktop sunshine-headless` works even while Android owns the screen.

## Notes and caveats

- The Waydroid images are the official upstream ones (LineageOS 20, Android 13,
  GAPPS channel so the Play Store is available). Switch to the `VANILLA.json`
  channel in `files/scripts/bake-android-moonlight.sh` for a smaller image.
  Community Android 14+ images are not covered by Waydroid's own tooling.
- Steam requires a login once; Sunshine's credentials are set up on first run.
- The kiosk user is detected at first boot. To re-run provisioning (for example
  after changing the user), delete `/var/lib/kiosk/.provisioned` and reboot.
- If the machine is not meant to boot into Android, remove
  `/etc/plasmalogin.conf.d/zz-kiosk-autologin.conf`; the streaming session still
  runs.
