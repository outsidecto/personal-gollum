# Gollum config, loaded with --config by start_gollum.

# Allow inline style="" attributes in pages (stripped by the sanitizer by default).
::Loofah::HTML5::SafeList::ALLOWED_ATTRIBUTES.add('style')

# Don't do reverse DNS lookups on each request (slow when DNS is flaky).
require 'socket'
Socket.do_not_reverse_lookup = true
require 'webrick'
WEBrick::Config::HTTP[:DoNotReverseLookup] = true

# Render Markdown with commonmarker, allowing raw HTML. Gollum uses the first entry in
# MARKDOWN_GEMS whose gem loads; 'commonmarker' is always first, so it wins, and gollum's
# kramdown entry stays behind it as a fallback if commonmarker ever fails to load.
# commonmarker 3.x turns every GFM extension off by default (1.x/2.x had these on), so
# tables, strikethrough, autolinks, task lists and heading anchors must be enabled here.
COMMONMARKER_OPTIONS = {
  render: { unsafe: true },
  extension: { table: true, strikethrough: true, autolink: true, tasklist: true, header_ids: '' },
}.freeze
GitHub::Markup::Markdown::MARKDOWN_GEMS['commonmarker'] = proc do |content|
  Commonmarker.to_html(content, options: COMMONMARKER_OPTIONS)
end
