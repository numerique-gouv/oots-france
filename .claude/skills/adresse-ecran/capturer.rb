# Captures each page given, at 1280 and 375 px wide, full height, into the directory given.
# Runs in the web container, which has Chromium and Ferrum, from standard input:
#   docker compose exec -T web bundle exec ruby - tmp/captures <url>… < <principal>/.claude/skills/adresse-ecran/capturer.rb
require 'ferrum'
require 'fileutils'
require 'uri'

directory, *urls = ARGV
abort 'usage: ruby - <directory> <url>…' if urls.empty?
FileUtils.mkdir_p(directory)
browser = Ferrum::Browser.new(browser_options: { 'no-sandbox' => nil }, timeout: 30)
urls.each_with_index do |url, index|
  slug = URI.decode_www_form_component(URI(url).query.to_s[/(?:^|&)to=([^&]*)/, 1] || URI(url).path)
  slug = slug.delete_prefix('/').tr('/?=&', '-')
  slug = 'accueil' if slug.empty?
  [1280, 375].each do |width|
    browser.resize(width: width, height: 900)
    browser.go_to(url)
    path = File.join(directory, format('%<index>02d-%<slug>s-%<width>d.png', index: index, slug: slug[0, 60], width: width))
    browser.screenshot(path: path, full: true)
    puts "#{path}  #{browser.url}"
  end
end
browser.quit
