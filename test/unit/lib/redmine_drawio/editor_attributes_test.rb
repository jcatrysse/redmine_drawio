# frozen_string_literal: true

require 'test_helper'

module RedmineDrawio
  # The name of a diagram is data for the editor, never part of a script
  class EditorAttributesTest < ActiveSupport::TestCase
    include ApplicationHelper
    include ERB::Util

    fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles, :enabled_modules,
             :wikis, :wiki_pages, :wiki_contents, :attachments

    NAME = 'a&#39+b+&#39 & c'

    def setup
      User.current = User.find(1)
      @project = Project.find(1)
    end

    def teardown
      User.current = nil
    end

    def test_a_png_diagram
      assert_editor_attributes diagram("#{NAME}.png", 'img.drawioDiagram'), 'png'
    end

    def test_an_svg_diagram
      [true, false].each do |enabled|
        # without the setting the macro shows no svg; the helper still builds an <img>
        with_settings(plugin_redmine_drawio: { 'drawio_svg_enabled' => enabled }) do
          html = Macros.encapsulateSvg(+'<svg></svg>', '', "#{NAME}.svg", 'Wiki', "#{NAME}_1.svg", false)
          assert_editor_attributes Nokogiri::HTML5.fragment(html).at_css('span.drawioDiagram'), 'svg'
        end
      end
    end

    def test_an_xml_diagram
      element = diagram("#{NAME}.xml", 'div.mxgraph')
      assert_editor_attributes element, 'xml'
      handler = JSON.parse(element['data-mxgraph'])['toolbar-buttons']['edit']['handler']
      assert_match(/\Adg_[a-z]{8}\z/, handler)
      assert_equal element['id'], handler
    end

    def test_the_handler_of_a_toolbar_button_is_never_run_as_a_script
      script = File.read(File.expand_path('../../../../assets/javascripts/drawioEditor.js', __dir__))
      assert_includes script, "typeof($2)==='string'?editHandlerOf($2):$2"
      assert_not_includes script, 'eval($2)'
    end

    def test_a_diagram_the_reader_may_not_edit
      User.current = User.anonymous
      Role.anonymous.remove_permission!(:edit_wiki_pages)
      %w[png xml].each do |type|
        element = diagram("#{NAME}.#{type}", '.drawioDiagram, .mxgraph')
        assert_empty element.attributes.keys.grep(/drawio|\Aon/), type
      end
    end

    private

    def diagram(name, selector)
      html = with_settings(text_formatting: 'common_mark') do
        textilizable("{{drawio_attach(#{name})}}", object: WikiPage.find(1).content)
      end
      Nokogiri::HTML5.fragment(html).at_css(selector)
    end

    def assert_editor_attributes(element, type)
      assert_equal "#{NAME}.#{type}", element['data-drawio-original']
      assert_equal "#{NAME}_1.#{type}", element['data-drawio-file']
      assert_equal 'false', element['data-drawio-dmsf']
      assert_equal '', element['data-drawio-page']
      assert_empty element.attributes.keys.grep(/\Aon/)
    end
  end
end
