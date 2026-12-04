require 'rails_helper'

RSpec.describe 'The content security policy' do
  def policy = response.headers['Content-Security-Policy']

  def directive(name) = policy.split(';').map(&:strip).find { it.start_with?("#{name} ") }

  before { declare_france_connect(fake_france_connect) }

  { 'the front page' => '/', 'the login of the administration space' => '/admin/session/new',
    'the entrance of the demonstration' => '/demonstration' }.each do |page, path|
    describe page do
      before { get path }

      it 'is enforced, never merely reported' do
        expect(response).to have_http_status(:ok)
        expect(policy).to be_present
        expect(response.headers['Content-Security-Policy-Report-Only']).to be_nil
      end

      it "admits the deployment's own origin alone by default" do
        expect(directive('default-src')).to eq("default-src 'self'")
      end

      it 'admits an inline script under the nonce of the response alone' do
        expect(directive('script-src')).to match(/\Ascript-src 'self' 'nonce-[^']+'\z/)
      end

      it 'carries that nonce on every inline script of the page' do
        nonce = directive('script-src')[/'nonce-([^']+)'/, 1]
        inline = response.parsed_body.css('script:not([src])')

        expect(inline).not_to be_empty
        expect(inline.pluck('nonce')).to all(eq(nonce))
      end

      # The return form of a preview session posts to whatever address the
      # correspondent chose.
      it 'leaves the destination of a form free' do
        expect(directive('form-action')).to be_nil
      end
    end
  end

  it 'draws a fresh nonce for every response' do
    get '/'
    first = directive('script-src')
    get '/'

    expect(directive('script-src')).not_to eq(first)
  end
end
