# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# The texts of the languages that are kept complete
class TranslationsTest < ActiveSupport::TestCase
  LANGUAGES = %w[nl de es].freeze
  TEXTS = {
    'de' => {
      'drawio_dlg_initialZoom' => 'Anfangszoom'
    }
  }.freeze

  TEXTS.each do |locale, texts|
    define_method("test_#{locale}_texts_are_translated") do
      texts.each { |key, text| assert_equal text, ::I18n.t(key, locale: locale), key }
    end
  end

  def test_the_languages_have_every_english_text_with_its_interpolations
    wrong = LANGUAGES.index_with { |locale| differences(texts('en'), texts(locale)) }
    assert_equal({}, wrong.reject { |_, keys| keys.empty? })
  end

  # The tooltip of a diagram that can be edited, whatever its format
  def test_the_tooltips_of_a_diagram_are_in_the_language_of_the_user
    { 'nl' => %w[Dubbelklik\ om\ het\ diagram\ te\ bewerken Bewerken], 'en' => %w[Double\ click\ to\ edit\ diagram Edit] }.each do |locale, (hint, edit)|
      ::I18n.with_locale(locale) do
        svg = RedmineDrawio::Macros.encapsulateSvg(+'<svg/>', '', 'a.svg', 'Wiki', 'a.svg', false)
        assert_equal hint, Nokogiri::HTML.fragment(svg).at_css('.drawioDiagram')['title']
        png = RedmineDrawio::Macros.encapsulatePng('', '', 'a.png', 'Wiki', 'a.png', false)
        assert_equal hint, Nokogiri::HTML.fragment(png).at_css('img')['title']
        xml = RedmineDrawio::Macros.encapsulateXml({}, '', 'a', 'Wiki', 'a', false)
        assert_equal edit, JSON.parse(Nokogiri::HTML.fragment(xml).at_css('.mxgraph')['data-mxgraph'])['toolbar-buttons']['edit']['title']
      end
    end
  end

  def test_the_toolbar_has_every_text_in_dutch
    english, dutch = %w[en nl].map do |locale|
      file = File.expand_path("../../assets/javascripts/lang/drawio_jstoolbar-#{locale}.js", __dir__)
      File.exist?(file) ? File.read(file).scan(/^Drawio\.strings\['(\w+)' *\] = ['"](.+)['"];$/).to_h : {}
    end
    assert_not_empty english
    assert_equal english.keys, dutch.keys
    assert_equal [], english.keys.select { |key| english[key] == dutch[key] }
  end

  private

  # Every text of this plugin in one language: { 'label_x' => 'X', 'label_y.one' => 'Y' }
  def texts(locale)
    flatten(YAML.load_file(File.expand_path("../../config/locales/#{locale}.yml", __dir__))[locale])
  end

  def differences(english, translated)
    english.reject { |key, text| translated.key?(key) && names(text) == names(translated[key]) }.keys
  end

  def names(text) = text.scan(/%\{\w+\}/).uniq.sort

  def flatten(tree, prefix = nil)
    tree.each_with_object({}) do |(key, value), all|
      path = [prefix, key].compact.join('.')
      value.is_a?(Hash) ? all.merge!(flatten(value, path)) : all[path] = value.to_s
    end
  end
end
