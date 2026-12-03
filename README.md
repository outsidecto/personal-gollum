# personal-gollum

There are great wikis you can run like Notion and Obsidian but I like Gollum, which is similar to
the wiki functionality on GitHub.

This is a wrapper that provides for a local Gollum that can be exposed via Nginx with an OAuth proxy
in front. This started as a fairly primitive personal project. Then I evolved it (with Claude) to
have better management. Then I used Claude to bring it to the current state so others can use this.

I keep my wiki files in Dropbox. I think this works a little better than pushing wiki files up to
GitHub. With the files local but backed up to Dropbox, I control the perimeter and trust Dropbox
to protect my files.

I also have a folder within the general wiki that is served more publicly in read-only fashion.
The upshot of all this is that I can have two wikis, one personal that requires auth, and one
public -- in the same directory tree -- that doesn't require auth. That second public wiki is
at https://wiki.7fff.com

With this, you can run one or two [Gollum](https://github.com/gollum/gollum) wikis on a Mac as macOS
LaunchDaemons, behind nginx, with optional GitHub login via
[oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy).

Both instances serve the same git repository:

- **private**: the whole wiki, editable, optionally behind GitHub OAuth.
- **public**: a read-only view of one subdirectory (e.g. `public/`).

Either one can be turned off.

```
Client -> nginx (443) -> oauth2-proxy (4180) -> gollum (9999)   # private, AUTH=github
Client -> nginx (443) -> gollum (9999)                          # private, AUTH=none
Client -> nginx (443) -> gollum (9998)                          # public
```

The services listen only on `127.0.0.1` (`BIND_HOST`), so nginx is the only way in. They start at
boot, restart on crash (`KeepAlive`), and run as the user who installed them. All settings, ports
included, live in `gollum.conf`. The checkout can live anywhere: `install` writes the plists and
nginx sites with this checkout's real path.

## Requirements

- macOS on Apple Silicon or Intel, with [Homebrew](https://brew.sh)
- [mise](https://mise.jdx.dev/) (`brew install mise`) for the pinned Ruby in `mise.toml`
- nginx (`brew install nginx`) and TLS certificates, e.g. from `brew install certbot`
- For `AUTH=github`: oauth2-proxy (`brew install oauth2_proxy`, or a release binary dropped into the
  checkout as `./oauth2-proxy`) and a GitHub OAuth app

## Setup

```sh
git clone <this repo> ~/src/personal-gollum && cd ~/src/personal-gollum
mise install                       # the Ruby pinned in mise.toml
mise exec -- bundle install

cp gollum.conf.example gollum.conf # then edit: wiki path, ports, hostnames, AUTH
cp .wiki_settings.example .wiki_settings && chmod 600 .wiki_settings   # AUTH=github only

sudo ./install                     # LaunchDaemons: write plists and start the services
sudo ./install nginx               # nginx sites and log rotation, then test and reload nginx
./gollum-status
```

Then give ruby access to the wiki folder if it is under `~/Library/CloudStorage` ([TCC](#tcc),
below).

Re-run `sudo ./install` (and `sudo ./install nginx`) whenever you change `gollum.conf` or move the
checkout. `sudo ./uninstall [daemons|nginx|all]` removes what install added.

## Configuration

`gollum.conf` is a bash file; `gollum.conf.example` documents every setting. The main ones:

| Setting                               | Meaning                                                        |
|---------------------------------------|----------------------------------------------------------------|
| `WIKI_PATH`                           | The wiki's git repository                                      |
| `PRIVATE_PORT`, `PUBLIC_PORT`         | Gollum ports; leave one empty to disable that instance         |
| `PRIVATE_ROOT`, `PUBLIC_ROOT`         | `/` for the whole repo, or a subdirectory                      |
| `PRIVATE_FLAGS`, `PUBLIC_FLAGS`       | `ro` (read-only) and/or `h1` (first h1 is the page title)      |
| `PRIVATE_HOSTNAME`, `PUBLIC_HOSTNAME` | nginx server names; empty = no nginx site                      |
| `AUTH`                                | `github` (oauth2-proxy in front of the private wiki) or `none` |
| `AUTH_PORT`, `AUTH_EMAIL_DOMAINS`     | oauth2-proxy port and the email domains allowed to sign in     |
| `LABEL_PREFIX`                        | launchd labels are `<prefix>.<name>`                           |
| `LOG_DIR`                             | Service and nginx logs; default `~/Library/Logs/gollum`        |
| `BIND_HOST`                           | Listen address for all services; keep `127.0.0.1`              |

With `AUTH=none`, anyone who can reach the private site can edit the wiki. Only use it on a private
network (LAN-only nginx, Tailscale, nginx `auth_basic`, ...).

## Day to day

    sudo ./gollum-start [name]           # start all services, or just one
    sudo ./gollum-stop [name]            # stop (launchd bootout, then kill anything left on the port)
    ./gollum-status                      # table of services and listeners (sudo adds launchd status)
    ./gollum-tail <name>                 # last 50 lines of stderr
    ./gollum-tail <name> stderr 0        # follow
    ./gollum-tail <name> all 200         # last 200 lines of stderr and stdout

Service names are `PRIVATE_NAME`, `PUBLIC_NAME` and `AUTH_NAME` from `gollum.conf`; `./gollum-tail`
with no arguments lists them.

Changes to the launcher scripts (`start_gollum`, `start_oauth2_proxy`) or `config.rb` take effect on
the next service restart; no reinstall needed.

To run a gollum by hand, for testing, use a free port:

    ./start_gollum ~/wiki 4567 /                # whole repo, editable
    ./start_gollum ~/wiki 4567 public ro h1     # public/, read-only, h1 titles

## Files

    gollum.conf.example     # all settings, documented (copy to gollum.conf)
    .wiki_settings.example  # oauth2-proxy secrets (copy to .wiki_settings, mode 600)
    install, uninstall      # set up / remove LaunchDaemons, nginx sites, log rotation
    gollum-start, -stop, -status, -tail
    start_gollum            # launcher for a gollum instance (finds mise, then exec)
    start_oauth2_proxy      # launcher for oauth2-proxy (secrets via environment)
    lib/common.sh           # shared: reads gollum.conf, lists the enabled services
    templates/nginx-site.conf
    config.rb               # gollum configuration (HTML sanitizer, Markdown renderer)
    mise.toml, Gemfile, Gemfile.lock

Not in git: `gollum.conf`, `.wiki_settings`, and `oauth2-proxy` if you put the binary here.

Installed elsewhere by `install`:

    /Library/LaunchDaemons/<prefix>.<name>.plist
    $NGINX_SERVERS_DIR/<hostname>                  # default /opt/homebrew/etc/nginx/servers
    /etc/newsyslog.d/<prefix>.gollum.conf          # nginx log rotation
    $LOG_DIR/                                      # default ~/Library/Logs/gollum

## Markdown

`config.rb` renders Markdown with commonmarker and allows raw HTML and inline `style` attributes.
commonmarker 3.x turns every GitHub-flavored extension off by default, so `config.rb` turns tables,
strikethrough, autolinks, task lists and heading anchors back on. The Gemfile pins `commonmarker ~>
3.0` so a future major version can't change that silently.

Gollum uses the first renderer in `MARKDOWN_GEMS` whose gem loads; commonmarker is first, and
gollum's own kramdown stays behind it as a fallback. To see which one is in use:

    mise exec -- bundle exec ruby -e 'require "gollum-lib"; require "webrick"; load "config.rb"; p GitHub::Markup::Markdown.implementation_name'

## Ruby and mise

LaunchDaemons start with a bare `PATH` (`/usr/bin:/bin:/usr/sbin:/sbin`) and no shell setup, so
`start_gollum` looks for mise at `/opt/homebrew/bin/mise`, `/usr/local/bin/mise` and
`~/.local/bin/mise` (or `MISE` in `gollum.conf`), then runs:

    mise exec -- bundle exec gollum ...

from the checkout, so mise reads `mise.toml`. `mise exec` replaces itself with gollum, so launchd's
`KeepAlive` tracks gollum directly. Gems install into that mise Ruby's gem directory; `bundle exec`
loads exactly the versions in `Gemfile.lock`.

To change the Ruby version: edit `mise.toml`, run `mise install` and `mise exec -- bundle install`,
restart the services, and re-approve TCC for the new ruby.

## oauth2-proxy

`start_oauth2_proxy` uses `OAUTH2_PROXY_BIN`, else `./oauth2-proxy` in the checkout, else
Homebrew's. It sources `.wiki_settings` and passes the secrets as `OAUTH2_PROXY_*` environment
variables rather than flags, so they don't appear in `ps`.

The GitHub OAuth app's callback URL is `https://<PRIVATE_HOSTNAME>/oauth2/callback`. An
unauthenticated request gets oauth2-proxy's sign-in page with status 403; that's normal.

## nginx and TLS

`sudo ./install nginx` writes one site per hostname from `templates/nginx-site.conf`, skips any
hostname without a certificate in `$CERT_DIR/<hostname>/`, runs `nginx -t`, and reloads nginx,
putting the previous files back if the test fails. Edit the template rather than the generated
files.

nginx refuses to start if *any* file in `servers/` references a missing certificate or file,
including sites unrelated to the wiki. `sudo nginx -t` shows which.

Certificates must be renewed by something outside this repo, e.g. a root cron job or LaunchDaemon
running `certbot renew --deploy-hook "nginx -s reload"`.

## Logs

Each service writes `$LOG_DIR/<name>.stdout.log` and `<name>.stderr.log`; nginx writes
`$LOG_DIR/nginx.<hostname>.{access,error}.log`. The nginx logs are rotated by newsyslog. The service
logs are not: launchd holds them open and never reopens them, so newsyslog can't rotate them safely.
They stay small unless a service crash-loops; to reset one, truncate it in place (`: > file`) rather
than deleting it.

## Dropbox and iCloud folders

If `WIKI_PATH` is under `~/Library/CloudStorage` (Dropbox, iCloud Drive, ...), two macOS mechanisms
get in the way of a LaunchDaemon.

### TCC

That folder is protected by TCC (Transparency, Consent, and Control). Until ruby has been granted
access, gollum binds its port but requests hang. Approve the dialog asking to let ruby access the
folder; that needs a GUI session on the Mac (Screen Sharing, or VNC over SSH: `ssh -L
5900:localhost:5900 <mac>` then `open vnc://localhost`). The grant survives reboots but has to be
repeated when the ruby binary changes.

### Online-only (evicted) files

The File Provider can replace little-used files with empty "dataless" placeholders, and the wiki's
`.git/objects` are prime candidates, so any page can break with a Sinatra 500:

- `Rugged::OSError - failed to read descriptor: Resource deadlock avoided` (under launchd, which
  can't trigger the download)
- `Rugged::OdbError: object not found - no match for id (...)`, even though `git cat-file -t <id>`
  in the wiki finds the object

Check, and download them again from a logged-in shell:

    find "$WIKI_PATH" -flags +dataless | wc -l      # should print 0
    cd "$WIKI_PATH" && find . -flags +dataless -type f -print0 | xargs -0 cat > /dev/null

To prevent it, mark the wiki folder **Make available offline** in Finder.

## Troubleshooting

**A service keeps restarting.** `sudo ./gollum-status` shows the last exit status and `./gollum-tail
<name>` shows why.

- Exit 126 or `mise not found`: install mise or set `MISE` in `gollum.conf`.
- `Could not find 'bundler' (x.y.z)`: gollum ran under the system ruby; check the `Ruby version:`
  line in the stdout log.
- `Missing .../gollum.conf` or `.wiki_settings`: copy the `.example` file.

**"Bootstrap failed: 5: Input/output error"** from `gollum-start` or `install`: the label is stuck
in launchd. `sudo launchctl bootout system/<label>`, then try again.

**Markdown tables, `~~strike~~`, task lists or bare URLs show as raw text**: commonmarker is running
without its extensions; see [Markdown](#markdown).

**`https://` refuses connections**: nginx isn't running or its config fails; `sudo nginx -t`.

**Testing on the Mac itself**: add `127.0.0.1 <hostname>` to `/etc/hosts`, or go straight to
`http://127.0.0.1:<port>` (no nginx, no auth).
