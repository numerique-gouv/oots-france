# Captures each page given, at 1280 and 375 px wide, full height, into the directory given.
# Runs in the web container, which has Chromium and Ferrum, from standard input:
#   docker compose exec -T web bundle exec ruby - tmp/captures <url>… < <principal>/.claude/skills/adresse-ecran/capturer.rb
# A page that lands on the login form goes through the development button, then is loaded again.
require 'ferrum'
require 'fileutils'
require 'uri'

directory, *urls = ARGV
abort 'usage: ruby - <directory> <url>…' if urls.empty?
FileUtils.mkdir_p(directory)
browser = Ferrum::Browser.new(browser_options: { 'no-sandbox' => nil }, timeout: 30)
urls.each_with_index do |url, index|
  slug = URI(url).path.delete_prefix('/').tr('/', '-')
  slug = 'accueil' if slug.empty?
  [1280, 375].each do |width|
    browser.resize(width: width, height: 900)
    browser.go_to(url)
    if (button = browser.at_xpath("//button[contains(., 'sans ProConnect')]"))
      button.click
      browser.network.wait_idle
      browser.go_to(url)
    end
    path = File.join(directory, format('%<index>02d-%<slug>s-%<width>d.png', index: index, slug: slug[0, 60], width: width))
    browser.screenshot(path: path, full: true)
    puts "#{path}  #{browser.url}"
  end
end
browser.quit
