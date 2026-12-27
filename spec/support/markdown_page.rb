# frozen_string_literal: true

# A page of this repository in Markdown, with its texts and its blocks of code.
class MarkdownPage
  ROOT = File.expand_path('../..', __dir__)
  FENCE = /\A( *)```(\w*)\n\z/

  # A block of code. Its name has the page and the heading, such as `README.md: Many objects`. The
  # second block in the same language under a heading has ` (2)` at the end.
  Block = Data.define(:name, :language, :code)

  # The README and the pages in docs/.
  def self.all
    ['README.md', *Dir.glob('docs/*.md', base: ROOT).sort].map { |path| new(path) }
  end

  # The text under each heading, without the blocks of code.
  attr_reader :sections

  attr_reader :path, :blocks

  def initialize(path)
    @path = path
    @blocks = []
    @sections = {}
    read(File.readlines(File.join(ROOT, path)))
  end

  # What the links lead to: a URL, a file, or a heading of this page as `#name`.
  def links = sections.values.join.scan(/\]\(([^)\s]+)\)|^\[[^\]]+\]: (\S+)/).flatten.compact

  # The names that a link to a heading can have, as GitHub makes them.
  def anchors
    sections.keys.map { |heading| heading.downcase.gsub(/[^a-z0-9 _-]/, '').tr(' ', '-') }
  end

  private

  def read(lines)
    until lines.empty?
      line = lines.shift
      if (fence = line.match(FENCE))
        code = lines.slice!(0..lines.index("#{fence[1]}```\n"))[..-2]
        block(fence[2], code.map { |text| text.delete_prefix(fence[1]) }.join)
      elsif line.start_with?('#')
        sections[line.sub(/\A#+ /, '').chomp] = +''
      else
        sections.values.last << line
      end
    end
  end

  def block(language, code)
    name = "#{path}: #{sections.keys.last}"
    names = blocks.filter_map { |block| block.name if block.language == language }
    number = names.count { |other| other.sub(/ \(\d+\)\z/, '') == name } + 1
    name += " (#{number})" if number > 1
    blocks << Block.new(name: name, language: language, code: code)
  end
end
