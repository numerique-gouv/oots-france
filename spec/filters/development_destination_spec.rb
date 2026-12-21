require 'rails_helper'

RSpec.describe DevelopmentDestination do
  def path(requested) = described_class.new(requested, root: '/admin').path

  it 'leads to a page of the space' do
    expect(path('/admin/journal/subjects?page=2')).to eq('/admin/journal/subjects?page=2')
  end

  it 'leads to the root of the space when the link names none' do
    expect(path(nil)).to eq('/admin')
  end

  it 'keeps the root of the space itself, with or without a query' do
    expect([path('/admin'), path('/admin?lang=en')]).to eq(['/admin', '/admin?lang=en'])
  end

  # CA2 of OOTS-482.
  it 'never leads to another site' do
    expect(%w[https://ailleurs.example/admin //ailleurs.example/admin /admin//ailleurs.example /\\ailleurs.example]
      .map { path(it) }).to all(eq('/admin'))
  end

  it 'never leads outside the space' do
    expect(%w[/demo /administrateurs /espace-fournisseur /admin/../demo /admin/%2e%2e/demo].map { path(it) }).to all(eq('/admin'))
  end
end
