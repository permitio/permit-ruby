# frozen_string_literal: true

# Makes the guides work on the site that `yard doc` wrote to doc/. `bundle exec rake doc` runs it.
#
# The guides are written for GitHub. YARD copies their links, and gives a heading another ID than
# GitHub does. So this points a link to a guide to its page, and a link to any other file to GitHub,
# at the tag of this version. In the menu, each guide gets its heading as the name. At the end it
# checks every page, and fails if a link leads nowhere.

require 'cgi'
require 'pathname'
require 'uri'
require_relative '../lib/permit/version'

# The guides are the start page, and the files that .yardopts names after its line with a hyphen.
class GuideLinks
  SITE = 'https://permitio.github.io/permit-ruby/'
  GITHUB = 'https://github.com/permitio/permit-ruby'
  ON_MAIN = %r{\A#{GITHUB}/(?:blob|tree)/main/}
  # The lists of the pages, in which YARD names a guide after its file.
  MENUS = %w[file_list.html _index.html].freeze
  # What YARD writes before the text of a guide.
  START = "<div id='filecontents'>"

  Heading = Data.define(:id, :text)

  def initialize(root = File.expand_path('..', __dir__), version: Permit::VERSION)
    @root = Pathname(root)
    @site = @root.join('doc')
    @version = version
    options = @root.join('.yardopts').readlines(chomp: true)
    @first = options.filter_map { |line| line[/\A--readme (.+)/, 1] }.first
    others = options.drop(options.index('-') + 1)
    @pages = { @first => 'index.html', **others.to_h { |guide| [guide, page_of(guide)] } }
    @headings = @pages.transform_values { |page| headings(parts(page).last) }
  end

  # Changes the pages of the guides and the menus.
  def write
    MENUS.each { |menu| @site.join(menu).write(name_guides(@site.join(menu).read)) }
    # YARD writes the first guide twice: as the start page, and under its own name.
    [*@pages, [@first, page_of(@first)]].each do |guide, page|
      head, text = parts(page)
      text = text.gsub(/(?<= href="| src=")[^"]+/) do |link|
        CGI.escapeHTML(place(CGI.unescapeHTML(link), guide))
      end
      @site.join(page).write(head + text)
    end
  end

  # The links of all pages that lead nowhere, also those that YARD made.
  def broken
    pages = @site.glob('**/*.html').sort.to_h { |file| [file, file.read] }
    names = pages.transform_values { |html| html.scan(/ (?:id|name)=["']([^"']+)/).flatten }
    pages.flat_map do |file, html|
      links = html.scan(/ (?:href|src)=["']([^"']+)/).flatten.uniq
      links = links.reject { |link| link.match?(/\A[a-z]+:/) || there?(link, file, names) }
      page = file.relative_path_from(@site)
      links.map { |link| "#{page} has a link that leads nowhere: #{link}" }
    end
  end

  private

  def page_of(guide) = "file.#{File.basename(guide, '.*')}.html"

  # The page up to the text of the guide, and the rest.
  def parts(page)
    head, start, rest = @site.join(page).read.partition(START)
    raise "YARD wrote doc/#{page} without #{START}" if start.empty?

    [head + start, rest]
  end

  # The headings by the names that GitHub gives them.
  def headings(html)
    found = {}
    html.scan(%r{<h[1-6][^>]* id="([^"]+)"[^>]*>(.*?)</h[1-6]>}m) do |id, title|
      # Only what stands between the tags, such as those of code.
      text = CGI.unescapeHTML(title.scan(/(?:\A|>)([^<]+)/).join).strip
      name = text.downcase.gsub(/[^\p{Word}\- ]/, '').tr(' ', '-')
      # The second heading of the same name ends with -1.
      names = [name].chain((1..).lazy.map { |number| "#{name}-#{number}" })
      found[names.find { |key| !found.key?(key) }] = Heading.new(id: id, text: text)
    end
    found
  end

  def name_guides(menu)
    @pages.reduce(menu) do |html, (guide, page)|
      heading = @headings.fetch(guide).values.first
      next html unless heading

      name = CGI.escapeHTML(heading.text)
      html.gsub(/(<a href="#{Regexp.escape(page)}" title=")[^"]*">[^<]*/) do
        %(#{Regexp.last_match(1)}#{name}">#{name})
      end
    end
  end

  # Where a link of a guide leads on the site. One that leads nowhere stays, and `broken` finds it.
  def place(link, guide)
    # The changelog is also shown elsewhere, so it has the whole URL of a guide on GitHub.
    link = link.sub(ON_MAIN, '/')
    return 'index.html' if link == SITE
    return link.delete_prefix(SITE) if link.start_with?(SITE)
    return heading(guide, link) if link.start_with?('#')
    # YARD made the link to a class itself, and copied the pictures.
    return link if link.match?(/\A[a-z]+:/) || @site.join(link[/\A[^#]*/]).file?

    path = Pathname('/').join(guide).dirname.join(link).cleanpath.to_s.delete_prefix('/')
    in_repository(*path.split('#', 2)) || link
  end

  def in_repository(path, name = nil)
    return "#{@pages[path]}#{heading(path, "##{name}") if name}" if @pages.key?(path)
    return unless @root.join(path).exist?

    kind = @root.join(path).directory? ? 'tree' : 'blob'
    [[GITHUB, kind, @version, path].join('/'), name].compact.join('#')
  end

  def heading(guide, link)
    found = @headings.fetch(guide)[link.delete_prefix('#')]
    found ? "##{found.id}" : link
  end

  def there?(link, file, names)
    path, name = CGI.unescapeHTML(link).split('#', 2)
    path = URI.decode_uri_component(path.to_s.sub(/\?.*/, ''))
    target = path.empty? ? file : file.dirname.join(path)
    return target.file? if name.to_s.empty?

    names.fetch(target.cleanpath, []).include?(URI.decode_uri_component(name))
  end
end

if $PROGRAM_NAME == __FILE__
  guides = GuideLinks.new
  guides.write
  problems = guides.broken
  abort problems.join("\n") unless problems.empty?
end
