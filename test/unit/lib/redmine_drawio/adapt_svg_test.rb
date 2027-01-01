# frozen_string_literal: true

require 'test_helper'

module RedmineDrawio
  class AdaptSvgTest < ActiveSupport::TestCase

    # Single <script> tag
    def test_removes_single_script_tag
      svg = '<svg><script>alert(1)</script><circle/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_not_includes result, 'alert(1)'
    end

    # Multiple <script> tags
    def test_removes_all_script_tags
      svg = '<svg><script>alert(1)</script><script>alert(2)</script></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_not_includes result, 'alert(1)'
      assert_not_includes result, 'alert(2)'
    end

    # Multiline script block
    def test_removes_multiline_script_tag
      svg = "<svg><script>\nalert(1)\n</script></svg>"
      result = Macros.adaptSvg(svg, nil)
      assert_not_includes result, 'alert(1)'
    end

    # Case-mixed tag name
    def test_removes_mixed_case_script_tag
      svg = '<svg><sCriPt>alert(1)</sCriPt><circle/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_not_includes result, 'alert(1)'
    end

    # Event handler on root element
    def test_removes_onload_handler
      svg = '<svg onload="alert(1)"><circle/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/onload/i, result)
      assert_not_includes result, 'alert(1)'
    end

    # Event handler on a child element
    def test_removes_onclick_handler
      svg = '<svg><rect onclick="alert(1)" width="10" height="10"/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/onclick/i, result)
      assert_not_includes result, 'alert(1)'
    end

    # javascript: URL in href
    def test_neutralizes_javascript_href
      svg = '<svg><a href="javascript:alert(1)">click</a></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/javascript:/i, result)
    end

    # javascript: URL in xlink:href (SVG-specific)
    def test_neutralizes_javascript_xlink_href
      svg = '<svg><a xlink:href="javascript:alert(1)">click</a></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/javascript:/i, result)
    end

    # Safe content must be preserved
    def test_preserves_safe_svg_content
      svg = '<svg viewBox="0 0 100 100"><circle cx="50" cy="50" r="40" fill="red"/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_includes result, '<circle'
      assert_includes result, 'fill="red"'
    end

    # diagrams.net exports start with an XML declaration and a DOCTYPE; parsed as a
    # fragment they became visible text ("!DOCTYPE svg PUBLIC ...") above the diagram
    def test_drops_xml_declaration_and_doctype
      svg = %(<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" ) +
            %("http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd">\n<svg width="10px" height="10px"><circle/></svg>)
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/DOCTYPE|<\?xml/, result)
      assert_match(/\A<svg /, result)
      assert_includes result, '<circle'
    end

    # Allowlist (decision q3, 2026-10-07): only known SVG parts pass

    # <animate>/<set> can write a javascript: URL into href after the filter ran
    def test_removes_animation_elements_that_can_set_attributes
      svg = '<svg><a><animate attributeName="href" values="#;javascript:alert(1)"/>' \
            '<set attributeName="href" to="javascript:alert(2)"/><text>x</text></a></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/animate|<set|alert/, result)
      assert_includes result, '<text>x</text>'
    end

    # an iframe in a foreignObject runs its own document
    def test_removes_elements_that_load_documents
      svg = '<svg><foreignObject><div>label</div><iframe src="data:text/html,x"></iframe>' \
            '<object data="x.swf"></object><embed src="x"/></foreignObject></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/iframe|object|embed|data:text/, result)
      assert_includes result, '<div>label</div>'
    end

    # browsers ignore tabs and newlines inside a URL scheme
    def test_neutralizes_obfuscated_javascript_href
      svg = %(<svg><a href="java&#x09;script:alert(1)">a</a><a xlink:href=" JAVA\nSCRIPT:alert(2)">b</a></svg>)
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/script:/i, result)
    end

    def test_removes_data_urls_other_than_images
      svg = '<svg><a href="data:text/html;base64,PHNjcmlwdD4=">a</a>' \
            '<image href="data:image/png;base64,iVBORw0KGgo="/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_not_includes result, 'data:text/html'
      assert_includes result, 'data:image/png;base64,iVBORw0KGgo='
    end

    def test_removes_dangerous_css
      svg = '<svg><rect style="fill:red;background:url(javascript:alert(1))"/>' \
            '<style>rect{behavior:url(x.htc)}</style><circle style="fill:blue"/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/javascript|behavior/, result)
      assert_includes result, 'style="fill:blue"'
    end

    def test_keeps_links_and_drawio_source
      svg = '<svg content="&lt;mxfile&gt;&lt;/mxfile&gt;"><a href="https://example.com/x">x</a>' \
            '<a href="#cell-1">y</a></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_includes result, 'href="https://example.com/x"'
      assert_includes result, 'href="#cell-1"'
      assert_includes result, 'content="&lt;mxfile&gt;&lt;/mxfile&gt;"'
    end

    # a diagrams.net export keeps its shapes, gradients and html labels
    def test_default_svg_diagram_keeps_its_parts
      svg = File.read(Macros.imagePath('defaultImage.svg'), mode: 'rb')
      result = Macros.adaptSvg(svg, nil)
      %w[linearGradient stop rect path switch foreignObject div text content=].each do |part|
        assert_includes result, part
      end
      assert_includes result, 'Double click to'
    end

    def test_default_svg_diagram_starts_with_the_svg_element
      svg = File.read(Macros.imagePath('defaultImage.svg'), mode: 'rb')
      result = Macros.adaptSvg(svg, nil)
      assert_match(/\A<svg /, result)
      assert_not_includes result, 'DOCTYPE'
    end

    # A pixel size is applied to the root svg tag and the height is removed
    def test_applies_pixel_size
      svg = '<svg xmlns="x" width="203px" height="74px"><rect width="200"/></svg>'
      result = Macros.adaptSvg(svg, '300px')
      assert_includes result, 'viewBox="0 0 203 74"'
      assert_includes result, 'width="300px"'
      assert_not_includes result, 'width="203px"'
      assert_not_includes result, 'height="74px"'
    end

    # A percentage size is applied to the root svg tag and the height is removed
    def test_applies_percentage_size
      svg = '<svg xmlns="x" width="203px" height="74px"><rect width="200"/></svg>'
      result = Macros.adaptSvg(svg, '50%')
      assert_includes result, 'viewBox="0 0 203 74"'
      assert_includes result, 'width="50%"'
      assert_not_includes result, 'width="203px"'
      assert_not_includes result, 'height="74px"'
    end

    # The HTML parser treats `<div ... />` as an unclosed opening tag that
    # swallows the rest of the SVG (upstream tested this with an iframe; the
    # allowlist now removes iframes, so an allowed element is used here)
    def test_does_not_self_close_empty_html_elements
      svg = '<svg xmlns="http://www.w3.org/2000/svg">' \
            '<foreignObject><div xmlns="http://www.w3.org/1999/xhtml"></div></foreignObject>' \
            '<text x="0" y="0">trailing</text>' \
            '</svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(%r{<div[^>]*/>}, result, 'empty div must not be self-closed')
      assert_includes result, '</div>'
      assert_includes result, 'trailing', 'trailing markup must survive serialization'
    end

    # The scripts of the page act on data attributes and on classes of their own
    def test_removes_data_attributes_and_the_classes_of_the_scripts
      svg = '<svg xmlns="http://www.w3.org/2000/svg" class="ge-export-svg-auto" data-x="1" content="&lt;mxfile/&gt;">' \
            '<g data-cell-id="2" class="node gear"><foreignObject>' \
            '<div xmlns="http://www.w3.org/1999/xhtml" class="nodeLabel&#9;mxgraph geDiagramContainer" data-mxgraph="{}">a</div>' \
            '<span xmlns="http://www.w3.org/1999/xhtml" class="drawioDiagram" DATA-drawio-file="b.png">b</span>' \
            '<a xmlns="http://www.w3.org/1999/xhtml" href="/projects" data-method="post">c</a></foreignObject></g></svg>'
      page = Nokogiri::HTML5.fragment(Macros.adaptSvg(svg, nil))
      assert_empty page.css('*').flat_map { |element| element.attributes.keys }.grep(/\Adata-/i)
      assert_equal ['ge-export-svg-auto', 'node gear', 'nodeLabel', ''], page.css('[class]').map { |element| element['class'] }
      assert_equal '<mxfile/>', page.at_css('svg')['content']
      assert_equal %w[a b c], page.text.split
    end

    def test_keeps_a_label_with_a_body_around_it
      svg = '<svg xmlns="http://www.w3.org/2000/svg"><foreignObject>' \
            '<body xmlns="http://www.w3.org/1999/xhtml" class="x" onload="run()"><p>a <small>label</small></p></body>' \
            '</foreignObject></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/<body|onload/, result)
      assert_equal 'a label', Nokogiri::HTML5.fragment(result).at_css('foreignObject div.x p').text
    end

    # An iframe never reaches the page, so it cannot swallow anything either
    def test_removes_iframe_without_swallowing_trailing_markup
      svg = '<svg xmlns="http://www.w3.org/2000/svg">' \
            '<foreignObject><iframe src="https://example.org/"></iframe></foreignObject>' \
            '<text x="0" y="0">trailing</text>' \
            '</svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/iframe/, result)
      assert_includes result, 'trailing'
    end

    # The HTML parser reads `</br>` as a second line break
    def test_keeps_void_elements_self_closed
      svg = '<svg xmlns="http://www.w3.org/2000/svg">' \
            '<foreignObject><div xmlns="http://www.w3.org/1999/xhtml">line 1<br/>line 2</div></foreignObject>' \
            '</svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_includes result, 'line 1<br/>line 2'
      assert_not_includes result, '</br>'
    end

    # A browser ends a comment earlier than the XML parser does
    def test_removes_comments_and_processing_instructions
      markup = '<image href="x.png" onerror="run()"/>'
      svg = %(<!--><image/>--><svg xmlns="http://www.w3.org/2000/svg"><!-->#{markup}--><?x >#{markup}?>) +
            %(<g><!-- <a> --><rect/></g></svg><!-->#{markup}-->)
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/onerror|<!--|<\?/, result)
      assert_equal %w[g rect svg], elements(result)
    end

    # A browser reads the content of a CDATA section in a label as markup
    def test_keeps_the_text_of_a_cdata_section_as_text
      svg = '<svg xmlns="http://www.w3.org/2000/svg"><style><![CDATA[g > rect { fill: red; }]]></style><foreignObject>' \
            '<div xmlns="http://www.w3.org/1999/xhtml"><![CDATA[a <b onclick="run()">label</b>]]></div></foreignObject></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_not_includes result, 'CDATA'
      page = Nokogiri::HTML5.fragment(result)
      assert_equal %w[div foreignObject style svg], elements(result)
      assert_equal 'a <b onclick="run()">label</b>', page.at_css('div').text
      assert_match(/\Ag > rect:where\(\S+ \*\)\{ fill: red; \}\z/, page.at_css('style').text)
    end

    def test_checks_the_css_of_a_cdata_section
      result = Macros.adaptSvg('<svg><style><![CDATA[rect{behavior:url(x.htc)}]]></style><rect/></svg>', nil)
      assert_no_match(/style>|behavior/, result)
    end

    # Everything a diagram shows is in the file itself
    def test_removes_addresses_outside_the_diagram
      svg = '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">' \
            '<image href="https://example.com/a.png"/><image xlink:href="/attachments/download/1/a.png"/>' \
            '<filter id="f"><feImage href="//example.com/a.png"/></filter><linearGradient id="g" xlink:href="https://example.com/a.svg#g"/>' \
            '<rect fill="url(https://example.com/a.svg#g)" mask="u\72l(//example.com/a.svg#m)" clip-path="url(\'a.svg#c\')"/>' \
            '<foreignObject><table xmlns="http://www.w3.org/1999/xhtml" background="https://example.com/a.png"><tr><td>x</td></tr></table>' \
            '<img xmlns="http://www.w3.org/1999/xhtml" src="a.png" srcset="data:image/png;base64,AAAA 1x, https://example.com/a.png 2x"/>' \
            '<a xmlns="http://www.w3.org/1999/xhtml" href="#x" ping="#x https://example.com/">x</a></foreignObject></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_no_match(/example\.com|a\.png|a\.svg/, result)
      assert_equal %w[a feImage filter foreignObject image img linearGradient rect svg table tbody td tr], elements(result)
    end

    def test_removes_addresses_outside_the_diagram_from_css
      css = '@\69mport "https://example.com/a.css"; @import url(a.css); @namespace url(https://example.com/); ' \
            '.a{fill:red;background:u\72l( "https://example.com/a.png" )} .b{cursor:url(//example.com/a.cur),auto} ' \
            '.c{background:image-set("a.png" 1x)} @media print{.d{mask:url(a.svg#m);fill:blue}}'
      result = Macros.adaptSvg("<svg><style>#{css}</style>" \
                               '<rect style="fill:red;background:url(https://example.com/a.png)"/></svg>', nil)
      assert_no_match(/@import|@\\69|@namespace|url\(|image-set/, result)
      style = Nokogiri::HTML5.fragment(result).at_css('style').text
      assert_match(/\.a\S* \S*\{fill:red;/, style)
      assert_match(/@media\s+print\{\.d\S* \S*\{\S*fill:blue\}\}/, style)
      assert_includes result, 'style="fill:red;'
    end

    def test_keeps_the_images_fonts_and_parts_of_the_diagram_itself
      style = 'background:url(data:image/png;base64,AAAA);fill:url(#g);stroke:rgb(1, 2, 3)'
      css   = '@font-face{font-family:x;src:url(data:font/woff2;base64,AAAA)}'
      svg   = "<svg><style>#{css}</style>" \
              '<image href="data:image/svg+xml;base64,PHN2Zy8+"/><image href="data:image/jpeg;base64,AAAA"/>' \
              "<rect fill=\"url(#g)\" filter=\"url('#f')\" style=\"#{style}\"/></svg>"
      page = Nokogiri::HTML5.fragment(Macros.adaptSvg(svg, nil))
      assert_equal %w[data:image/svg+xml;base64,PHN2Zy8+ data:image/jpeg;base64,AAAA], page.css('image').map { |image| image['href'] }
      assert_equal ['url(#g)', "url('#f')", style], %w[fill filter style].map { |name| page.at_css('rect')[name] }
      assert_includes page.at_css('style').text, 'src:url(data:font/woff2;base64,AAAA)'
    end

    # The style sheet of an inlined diagram applies to the page
    def test_limits_a_style_sheet_to_the_diagram
      css = ':root{--c:red} a, [x=","] &gt; b::before{c:d} @media print{p{c:d}} @layer a, b; ' \
            'i{body:not(&amp;){c:d}} @scope (body){p{c:d}} @keyframes k{from{c:d}} /* x */'
      page  = Nokogiri::HTML5.fragment(Macros.adaptSvg("<svg class=\"x\"><style>#{css}</style></svg>", nil))
      scope = page.at_css('svg')['class'][/\Ax (dg_[a-z]{8})\z/, 1]
      assert scope
      assert_equal ['.S:where(.S,.S *){--c:red}',
                    'a:where(.S,.S *), [x=","] > b:where(.S,.S *)::before{c:d}',
                    '@media print{p:where(.S,.S *){c:d}}',
                    '@keyframes k{from{c:d}}'],
                   page.at_css('style').text.gsub(scope, 'S').squeeze(' ').split("\n")
    end

    # A browser does not decode the &gt; of a style sheet between HTML elements
    def test_moves_a_style_sheet_out_of_a_label
      svg = '<svg xmlns="http://www.w3.org/2000/svg"><foreignObject><div xmlns="http://www.w3.org/1999/xhtml">' \
            '<style>p &gt; b{c:d}</style><p><b>x</b></p></div></foreignObject></svg>'
      page = Nokogiri::HTML5.fragment(Macros.adaptSvg(svg, nil))
      assert_match(/\Ap > b:where/, page.at_css('svg > style').text)
      assert_nil page.at_css('div style')
    end

    # The copy of a <use> is part of the page, wherever its target is
    def test_use_refers_only_to_the_diagram_itself
      svg = '<svg xmlns:xlink="http://www.w3.org/1999/xlink"><use href="#shape"/><use xlink:href="#shape2"/>' \
            '<use id="a" href="/attachments/download/1/x.svg#a"/><use id="b" xlink:href="https://example.com/x.svg#a"/></svg>'
      result = Macros.adaptSvg(svg, nil)
      assert_includes result, 'href="#shape"'
      assert_includes result, 'xlink:href="#shape2"'
      assert_not_includes result, 'x.svg'
    end

    private

    # The elements a browser sees, sorted
    def elements(html)
      Nokogiri::HTML5.fragment(html).css('*').map(&:name).uniq.sort
    end
  end
end
