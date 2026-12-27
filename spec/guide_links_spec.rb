# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require_relative '../scripts/guide_links'

# `bundle exec rake doc` runs the script on the real site. These specs use a small one, in the form
# in which YARD writes it.
RSpec.describe GuideLinks do
  subject(:guides) { described_class.new(root, version: '1.2.3') }

  let(:root) { Dir.mktmpdir }

  # A page that YARD makes of a guide.
  def guide(text) = "<a href=\"index.html\">Index</a>\n<div id='filecontents'>#{text}</div>"

  def save(files)
    files.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(root, path)))
      File.write(File.join(root, path), text)
    end
  end

  def saved(path) = File.read(File.join(root, 'doc', path))

  # Where a link of the start page leads to after the script ran.
  def place(link)
    save('doc/index.html' => guide(%(<h1 id="Top_page">Top page</h1><a href="#{link}">Here</a>)))
    guides.write
    saved('index.html')[/<a href="([^"]+)">Here/, 1]
  end

  before do
    headings = '<h1 id="All_the_errors">All the <code>errors</code></h1>' \
               '<h2 id="What_s_new_">What&#39;s new?</h2><h2 id="What_s_new_2">What&#39;s new?</h2>'
    menu = '<a href="index.html" title="README">README</a>' \
           '<a href="file.errors.html" title="errors">errors</a>'
    save('.yardopts' => "--readme README.md\nlib/**/*.rb\n-\ndocs/errors.md\n",
         'docs/errors.md' => '', 'examples/check.rb' => '',
         'doc/index.html' => guide(''), 'doc/file.README.html' => guide(''),
         'doc/file.errors.html' => guide(headings), 'doc/file_list.html' => menu,
         'doc/_index.html' => menu,
         'doc/Permit/Client.html' => '<a href="../file_list.html?1">Files</a>' \
                                     '<h3 id="new-class_method">new</h3>')
  end

  after { FileUtils.remove_entry(root) }

  it 'leads from a guide to the page of another one' do
    expect(place('docs/errors.md')).to eq('file.errors.html')
    expect(place('https://github.com/permitio/permit-ruby/blob/main/docs/errors.md'))
      .to eq('file.errors.html')
    expect(guides.broken).to eq([])
  end

  it 'leads to a heading by the ID that YARD gave it' do
    expect(place('#top-page')).to eq('#Top_page')
    expect(place('docs/errors.md#all-the-errors')).to eq('file.errors.html#All_the_errors')
    expect(place('docs/errors.md#whats-new-1')).to eq('file.errors.html#What_s_new_2')
    expect(guides.broken).to eq([])
  end

  it 'leads to GitHub for a file that is not on the site' do
    github = 'https://github.com/permitio/permit-ruby'

    expect(place('examples/check.rb#L3')).to eq("#{github}/blob/1.2.3/examples/check.rb#L3")
    expect(place('examples')).to eq("#{github}/tree/1.2.3/examples")
  end

  it 'leads to a class within the site' do
    site = 'https://permitio.github.io/permit-ruby/'

    expect(place(site)).to eq('index.html')
    expect(place("#{site}Permit/Client.html#new-class_method"))
      .to eq('Permit/Client.html#new-class_method')
    expect(guides.broken).to eq([])
  end

  it 'leaves any other URL as it is' do
    expect(place('https://docs.permit.io/?a=1&amp;b=2')).to eq('https://docs.permit.io/?a=1&amp;b=2')
  end

  it 'finds each link that leads nowhere' do
    links = %w[docs/nothing.md docs/errors.md#nothing #nothing
               https://permitio.github.io/permit-ruby/Permit/Nothing.html
               https://github.com/permitio/permit-ruby/blob/main/NOTHING.md]

    expect(links.map { |link| [place(link), guides.broken] }).to eq(
      %w[docs/nothing.md file.errors.html#nothing #nothing Permit/Nothing.html /NOTHING.md]
        .map { |link| [link, ["index.html has a link that leads nowhere: #{link}"]] }
    )
  end

  it 'finds a link that leads nowhere on the page of a class' do
    save('doc/Permit/Client.html' => '<a href="../file.errors.html#nothing">Errors</a>')

    expect(guides.broken)
      .to eq(['Permit/Client.html has a link that leads nowhere: ../file.errors.html#nothing'])
  end

  it 'names a guide in the menus after its heading' do
    guides.write

    expect(described_class::MENUS.map { |menu| saved(menu) }).to all(
      eq('<a href="index.html" title="README">README</a>' \
         '<a href="file.errors.html" title="All the errors">All the errors</a>')
    )
  end

  it 'writes the name of a guide as text' do
    save('doc/file.errors.html' => guide('<h1 id="a">A "nil" &lt;b&gt; <i>&amp;</i> c</h1>'))
    guides.write

    expect(saved('file_list.html'))
      .to end_with('title="A &quot;nil&quot; &lt;b&gt; &amp; c">' \
                   'A &quot;nil&quot; &lt;b&gt; &amp; c</a>')
  end

  it 'fails if YARD writes its pages in another form' do
    save('doc/file.errors.html' => '<main>Text</main>')

    expect { guides }.to raise_error(%r{YARD wrote doc/file.errors.html without <div})
  end
end
