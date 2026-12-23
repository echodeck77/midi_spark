#!/usr/bin/env ruby
# The App Store page of Fourfold: read it, save it, upload Design/AppStore to it, and compare. NEVER submits, releases, or touches price,
# availability, privacy answers or the age rating (ferry 2026-12-23 §0.1) — it has no code for any of those.
#
#   ruby Scripts/appstore/listing.rb show                        every version: state, build, text lengths, image names
#   ruby Scripts/appstore/listing.rb save <version> <folder>     one version's text into <folder> (one file per field), and its image list
#   ruby Scripts/appstore/listing.rb verify <version>            compare the page with Design/AppStore, field by field and image by image
#   ruby Scripts/appstore/listing.rb upload <version> --yes      text and images 01…10 of Design/AppStore, replacing the version's images; then verify
#   ruby Scripts/appstore/listing.rb text <version> <field …> --yes    only the named fields: subtitle promotional_text description keywords release_notes
#   ruby Scripts/appstore/listing.rb images <version> --yes      only the images, replacing the version's own
#   ruby Scripts/appstore/listing.rb promo <version> --yes       the promotional text only (allowed on a live version, without a review)
#   ruby Scripts/appstore/listing.rb notes <version> --yes       only the notes for App Review: Design/AppStore/review-notes.txt (Apple wants a version's new features described there)
#   ruby Scripts/appstore/listing.rb attach <version> <build> --yes    make <build> the version's build, once Apple has processed it (waits up to 45 minutes)
#
# The key comes from the same three variables as Scripts/testflight-upload.sh and is never printed:
#   ASC_KEY_ID · ASC_ISSUER_ID · ASC_KEY_PATH
# `upload`, `text` and `images` run check-listing.py first and refuse if it fails, if the version is not editable, or without --yes.
require 'openssl'; require 'json'; require 'base64'; require 'net/http'; require 'uri'; require 'digest'; require 'fileutils'

BUNDLE = 'com.paulbarrett.Fourfold'
ROOT = File.expand_path('../..', __dir__)
STORE = File.join(ROOT, 'Design/AppStore')
IPAD13 = 'APP_IPAD_PRO_3GEN_129'
EDITABLE = %w[PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY]
# our file name → the API's attribute; the first group belongs to the version, the subtitle to the app's info record
VERSION_FIELDS = { 'promotional_text' => 'promotionalText', 'description' => 'description', 'keywords' => 'keywords', 'release_notes' => 'whatsNew' }

def env!(k) ENV[k].to_s.empty? ? abort("set #{k} (see Scripts/testflight-upload.sh)") : ENV[k] end
def b64(s) Base64.urlsafe_encode64(s, padding: false) end
def token
  return @tok if @tok && Time.now.to_i < @tok_until
  key = OpenSSL::PKey.read(File.read(env!('ASC_KEY_PATH'))); now = Time.now.to_i
  body = b64({ alg: 'ES256', kid: env!('ASC_KEY_ID'), typ: 'JWT' }.to_json) + '.' +
         b64({ iss: env!('ASC_ISSUER_ID'), iat: now - 10, exp: now + 900, aud: 'appstoreconnect-v1' }.to_json)
  r, s = OpenSSL::ASN1.decode(key.sign(OpenSSL::Digest::SHA256.new, body)).value.map { |x| [x.value.to_s(16).rjust(64, '0')].pack('H*') }
  @tok_until = now + 600; @tok = body + '.' + b64(r + s)
end
def api(method, path, body = nil)
  u = URI(path.start_with?('http') ? path : 'https://api.appstoreconnect.apple.com' + path)
  q = Net::HTTP.const_get(method.capitalize).new(u); q['Authorization'] = 'Bearer ' + token
  if body then q['Content-Type'] = 'application/json'; q.body = body.to_json end
  r = Net::HTTP.start(u.host, 443, use_ssl: true) { |h| h.request(q) }
  d = r.body.to_s.empty? ? {} : JSON.parse(r.body)
  abort "#{method.upcase} #{u.path} → #{r.code} #{(d['errors'] || []).map { |e| e['detail'] }.join(' | ')}" if r.code.to_i >= 300
  d
end

def app_id() @app_id ||= (api('get', "/v1/apps?filter[bundleId]=#{BUNDLE}")['data'].first || abort('app not found'))['id'] end
def versions() api('get', "/v1/apps/#{app_id}/appStoreVersions?limit=50&include=build") end
def version(name) versions['data'].find { |v| v['attributes']['versionString'] == name } || abort("no version #{name}") end
def state(v) v['attributes']['appVersionState'] || v['attributes']['appStoreState'] end
def only(list, what) list.size == 1 ? list.first : abort("expected one #{what}, found #{list.size}") end
def loc(v) only(api('get', "/v1/appStoreVersions/#{v['id']}/appStoreVersionLocalizations")['data'], 'language') end
# The subtitle lives on the app's info record; the live one and the one being prepared are separate records.
def info_loc(v)
  live = state(v) == 'READY_FOR_DISTRIBUTION' || state(v) == 'READY_FOR_SALE'
  i = api('get', "/v1/apps/#{app_id}/appInfos")['data'].find { |x| (x['attributes']['state'] == 'READY_FOR_DISTRIBUTION') == live } || abort('no matching app info')
  only(api('get', "/v1/appInfos/#{i['id']}/appInfoLocalizations")['data'], 'app info language')
end
def sets(l) api('get', "/v1/appStoreVersionLocalizations/#{l['id']}/appScreenshotSets")['data'] end
def shots(set) api('get', "/v1/appScreenshotSets/#{set['id']}/appScreenshots?limit=50")['data'] end
def ipad_set(l) sets(l).find { |s| s['attributes']['screenshotDisplayType'] == IPAD13 } end

def our_text(f) File.read(File.join(STORE, 'en-GB', f + '.txt'), encoding: 'UTF-8').chomp end
def our_images() Dir[File.join(STORE, 'screenshots', '*.png')].sort end

def show
  versions['data'].each do |v|
    l = loc(v); a = l['attributes']
    puts "#{v['attributes']['versionString']}  #{state(v)}  build #{attached(v) || 'none'}  release: #{v['attributes']['releaseType']}  language: #{a['locale']}"
    puts "  subtitle #{info_loc(v)['attributes']['subtitle'].inspect}"
    VERSION_FIELDS.each { |f, k| puts "  #{f.ljust(17)}#{a[k].to_s.size} characters" }
    s = ipad_set(l); puts "  images           #{s ? shots(s).map { |x| x['attributes']['fileName'] }.join(', ') : 'none'}"
  end
end

def save(name, folder)
  v = version(name); l = loc(v); a = l['attributes']; FileUtils.mkdir_p(folder)
  out = VERSION_FIELDS.map { |f, k| [f, a[k]] }.to_h
  i = info_loc(v)['attributes']
  out.merge!('name' => i['name'], 'subtitle' => i['subtitle'], 'support_url' => a['supportUrl'], 'marketing_url' => a['marketingUrl'], 'privacy_url' => i['privacyPolicyUrl'])
  out.each { |f, t| File.write(File.join(folder, f + '.txt'), t.to_s + "\n") unless t.to_s.empty? }
  s = ipad_set(l)
  list = s ? shots(s).map { |x| "#{x['attributes']['sourceFileChecksum']}  #{x['attributes']['fileName']}" } : []
  File.write(File.join(folder, 'images.md5'), list.join("\n") + "\n")
  puts "saved #{name} (#{state(v)}, #{a['locale']}): #{out.reject { |_, t| t.to_s.empty? }.keys.join(', ')}; #{list.size} images listed"
end

# The notes for App Review belong to the version but not to its public page. The contact details kept beside them are compared, never printed.
def review(v) api('get', "/v1/appStoreVersions/#{v['id']}/appStoreReviewDetail")['data'] || abort('this version has no review details yet') end
def our_notes() File.read(File.join(STORE, 'review-notes.txt'), encoding: 'UTF-8').chomp end

def verify(name)
  v = version(name); l = loc(v); a = l['attributes']; bad = 0
  row = lambda { |f, ok| bad += 1 unless ok; puts "  #{ok ? 'same     ' : 'DIFFERENT'} #{f}" }
  puts "#{name}: #{state(v)}"
  row.call('subtitle', info_loc(v)['attributes']['subtitle'] == our_text('subtitle'))
  VERSION_FIELDS.each { |f, k| row.call(f, a[k].to_s == our_text(f)) }
  row.call('review notes', review(v)['attributes']['notes'].to_s == our_notes)
  s = ipad_set(l); page = s ? shots(s).map { |x| x['attributes'] } : []; ours = our_images
  row.call("number of images (page #{page.size}, files #{ours.size})", page.size == ours.size)
  ours.zip(page).each { |f, p| row.call(File.basename(f), p && p['fileName'] == File.basename(f) && p['sourceFileChecksum'] == Digest::MD5.file(f).hexdigest && p.dig('assetDeliveryState', 'state') == 'COMPLETE') }
  puts bad.zero? ? 'EVERYTHING MATCHES' : "#{bad} DIFFERENT"
  bad.zero?
end

def patch(type, id, attrs) api('patch', "/v1/#{type}/#{id}", { data: { type: type, id: id, attributes: attrs } }) end

def send_image(set, file)
  data = File.binread(file); name = File.basename(file)
  r = api('post', '/v1/appScreenshots', { data: { type: 'appScreenshots', attributes: { fileName: name, fileSize: data.bytesize }, relationships: { appScreenshotSet: { data: { type: 'appScreenshotSets', id: set['id'] } } } } })['data']
  r['attributes']['uploadOperations'].each do |op|
    u = URI(op['url']); q = Net::HTTP.const_get(op['method'].capitalize).new(u.request_uri)
    op['requestHeaders'].each { |h| q[h['name']] = h['value'] }
    q.body = data.byteslice(op['offset'], op['length'])
    c = Net::HTTP.start(u.host, u.port, use_ssl: true) { |h| h.request(q) }
    abort "#{name}: upload part refused (#{c.code})" if c.code.to_i >= 300
  end
  patch('appScreenshots', r['id'], { uploaded: true, sourceFileChecksum: Digest::MD5.hexdigest(data) })
  60.times do
    s = api('get', "/v1/appScreenshots/#{r['id']}")['data']['attributes']['assetDeliveryState']
    return (puts "  sent #{name}"; r['id']) if s['state'] == 'COMPLETE'
    abort "#{name}: refused — #{s['errors']}" if s['state'] == 'FAILED'
    sleep 3
  end
  abort "#{name}: still processing after three minutes"
end

def editable(name)
  v = version(name)
  EDITABLE.include?(state(v)) ? v : abort("#{name} is #{state(v)}: nothing was changed")
end
def checked() system('python3', File.join(ROOT, 'Scripts/appstore/check-listing.py')) || abort('the check failed: nothing was uploaded') end

def text(name, fields)
  known = ['subtitle'] + VERSION_FIELDS.keys
  fields.all? { |f| known.include?(f) } && !fields.empty? || abort("fields: #{known.join(' ')}")
  checked; v = editable(name); l = loc(v); own = fields & VERSION_FIELDS.keys
  patch('appInfoLocalizations', info_loc(v)['id'], { subtitle: our_text('subtitle') }) if fields.include?('subtitle')
  patch('appStoreVersionLocalizations', l['id'], own.map { |f| [VERSION_FIELDS[f], our_text(f)] }.to_h) unless own.empty?
  a = loc(v)['attributes']; back = fields.map { |f| [f, (f == 'subtitle' ? info_loc(v)['attributes']['subtitle'] : a[VERSION_FIELDS[f]]) == our_text(f)] }
  back.each { |f, ok| puts "  #{ok ? 'saved and read back' : 'READ BACK DIFFERENT'} #{f}" }
  back.all?(&:last)
end

def notes(name)
  our_notes.size <= 4000 || abort("the notes are #{our_notes.size} characters, and 4000 is the limit: nothing was changed")
  v = editable(name); was = review(v); patch('appStoreReviewDetails', was['id'], { notes: our_notes })
  now = review(v)['attributes']; rest = lambda { |a| a.reject { |k, _| k == 'notes' } }
  puts "  #{now['notes'] == our_notes ? "review notes saved and read back (#{our_notes.size} characters)" : 'READ BACK DIFFERENT'}; contact and sign-in details #{rest.call(now) == rest.call(was['attributes']) ? 'unchanged' : 'CHANGED'}"
  now['notes'] == our_notes && rest.call(now) == rest.call(was['attributes'])
end

def images(name)
  checked; l = loc(editable(name))
  set = ipad_set(l) || api('post', '/v1/appScreenshotSets', { data: { type: 'appScreenshotSets', attributes: { screenshotDisplayType: IPAD13 }, relationships: { appStoreVersionLocalization: { data: { type: 'appStoreVersionLocalizations', id: l['id'] } } } } })['data']
  shots(set).each { |s| api('delete', "/v1/appScreenshots/#{s['id']}"); puts "  removed #{s['attributes']['fileName']}" }   # a set holds ten at most, so the old ones go first
  ids = our_images.map { |f| send_image(set, f) }
  api('patch', "/v1/appScreenshotSets/#{set['id']}/relationships/appScreenshots", { data: ids.map { |i| { type: 'appScreenshots', id: i } } })
end

def upload(name)
  text(name, ['subtitle'] + VERSION_FIELDS.keys) || abort('the text did not read back: the images were left alone')
  images(name); verify(name)
end

def attached(v) (d = api('get', "/v1/appStoreVersions/#{v['id']}/build")['data']) && d['attributes']['version'] end
def attach(name, number)
  v = editable(name); b = nil
  90.times do
    b = api('get', "/v1/builds?filter[app]=#{app_id}&filter[version]=#{number}&filter[preReleaseVersion.version]=#{name}&limit=5")['data'].first
    st = b && b['attributes']['processingState']
    abort "build #{number} is #{st}: nothing was changed" if %w[FAILED INVALID].include?(st)
    break if st == 'VALID'
    b = nil; sleep 30
  end
  b || abort("build #{number} of #{name} was not ready after 45 minutes: nothing was changed")
  puts "  #{name} had build #{attached(v) || 'none'}"
  api('patch', "/v1/appStoreVersions/#{v['id']}/relationships/build", { data: { type: 'builds', id: b['id'] } })
  now = attached(v); puts "  #{name} has build #{now || 'none'} (#{state(version(name))})"
  now == number
end

yes = ARGV.delete('--yes')
case ARGV[0]
when 'show' then show
when 'save' then save(ARGV[1] || abort('which version?'), ARGV[2] || abort('which folder?'))
when 'verify' then exit(verify(ARGV[1] || abort('which version?')) ? 0 : 1)
when 'upload' then abort('add --yes, once Paul has seen the list') unless yes; exit(upload(ARGV[1] || abort('which version?')) ? 0 : 1)
when 'text' then abort('add --yes, once Paul has said so') unless yes; exit(text(ARGV[1] || abort('which version?'), ARGV[2..]) ? 0 : 1)
when 'images' then abort('add --yes, once Paul has said so') unless yes; images(ARGV[1] || abort('which version?')); exit(verify(ARGV[1]) ? 0 : 1)
when 'notes' then abort('add --yes, once Paul has said so') unless yes; exit(notes(ARGV[1] || abort('which version?')) ? 0 : 1)
when 'attach' then abort('add --yes, once Paul has said so') unless yes; exit(attach(ARGV[1] || abort('which version?'), ARGV[2] || abort('which build?')) ? 0 : 1)
when 'promo'
  abort('add --yes, once Paul has said so') unless yes
  l = loc(version(ARGV[1] || abort('which version?'))); patch('appStoreVersionLocalizations', l['id'], { promotionalText: our_text('promotional_text') })
  puts loc(version(ARGV[1]))['attributes']['promotionalText'] == our_text('promotional_text') ? 'promotional text saved and read back' : 'READ BACK DIFFERENT'
else puts File.readlines(__FILE__)[1..16].map { |x| x.sub(/^# ?/, '') }
end
