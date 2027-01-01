# encoding: utf-8
require 'base64'
require 'crass'
require 'redmine'
require 'json'

module RedmineDrawio
    module Macros

        Redmine::WikiFormatting::Macros.register do
            desc <<EOF
This macro is deprecated. Use the drawio_attach macro instead.
EOF

            macro :drawio do |obj, args|
                return "«The drawio macro is deprecated, use the drawio_attach macro instead»"
            end
        end

        Redmine::WikiFormatting::Macros.register do
            desc <<EOF
Macro for embedding www.draw.io diagrams stored as attachments. Example usage:

{{drawio_attach(myDiagram[, ...options...])}}

The diagram is drawn from the attachment myDiagram.png (diagram esported as png+xml);
if the attachment does not exists a default diagram wil be drawn. Double click it to start
editing.

Supported diagrams format are:
* png: diagram exported as png+xml (embedded source diagram)
* svg: diagram exported as svg+xml (embedded source diagram)
* xml: classic diagram xml source
* drawio: same ax xml

Every time a diagram is saved, a new attachment will be created; for now you must
manually delete old attachments (missing Redmine API; version 3.3.0 seems to have included
an API to delete attachments but need investigation).

options:
size=number     : forced width of the diagram image; a bare number is in pixels,
                  append 'px' for pixels or '%' for a percentage (e.g. 300, 300px, 50%)

options specific for diagrams in XML format:
tbautohide=true : show the toolbar only when the mouse is over the diagram
hilight=#0000ff : color to hilight hyperlinks
layers=false    : enable layer selector (only for multi-layer diagrams)
page=false      : enable page control (only for multi-page diagrams)
zoom=false      : enable zoom controls
lightbox=false  : enable lightbox usage
EOF

            macro :drawio_attach do |obj, args|
                return "«Please save content first»" unless obj
                return "«Drawio diagrams are available only in issues and wiki pages»" unless obj.is_a?(WikiContent) or obj.is_a?(Issue) or obj.is_a?(Journal)

                args, options = extract_macro_options(args, :size, :hilight, :tbautohide, :lightbox, :zoom, :initialzoom, :page, :layers)
                diagramName   = RedmineDrawio::Macros.strip_non_filename_chars(args.first)

                return "«Please set a diagram name»".html_safe unless diagramName
                return "«Only png, svg and xml diagram formats are supported»".html_safe unless diagramName =~ /.*(\.(png|svg|xml|drawio))?$/i
                return "svg diagrams are disabled by the administrator" unless DrawioSettings.svg_enabled? || not(diagramName =~ /.*\.svg$/i)

                # defalts
                hilight     = "#0000ff"
                tbautohide  = true
                lightbox    = false
                size        = nil
                page        = 0
                layers      = ''
                zoom        = false
                initialZoom = 100

                size        = RedmineDrawio::Macros.normalize_dimension(options[:size]) unless options[:size].blank?
                # parameters checkings
                hilight     = options[:hilight]            unless options[:hilight].blank?
                tbautohide  = options[:tbautohide].to_bool unless options[:tbautohide].blank?
                lightbox    = options[:lightbox].to_bool   unless options[:lightbox].blank?
                zoom        = options[:zoom].to_bool       unless options[:zoom].blank?
                initialZoom = options[:initialzoom].to_i   unless options[:initialzoom].blank?
                page        = options[:page].to_i          unless options[:page].blank?
                layers      = options[:layers]             unless options[:layers].blank?

                inlineStyle = ""
                inlineStyle = "width:#{size};" if size

                if obj.is_a?(WikiContent)
                    container = obj.page
                    title     = container.title
                    canEdit   = User.current.allowed_to?(:edit_wiki_pages, @project)
                elsif obj.is_a?(Journal)
                    container = obj
                    title     = nil  # not necessary
                    canEdit   = container.editable_by?(User.current)
                else
                    container = obj
                    title     = nil  # not necessary
                    canEdit   = container.editable?(User.current)
                end

                # Add an extension, if missing
                diagramName += ".png" if File.extname(diagramName.strip) == ""
                diagramExt  = File.extname(diagramName.strip)

                # Search attachment position
                attach = container.attachments.select { |attachment| attachment.filename == diagramName } .last

                if canEdit
                    # Diagram and document are editable
                    if Redmine::Plugin.installed?(:easy_redmine)
                        # EasyRedmine can update the attachment without duplications
                        saveName = diagramName
                    else
                        if diagramName =~ /_\d+\./
                            saveName = diagramName.sub(/_(\d+)/) {|v| v.next } # increment version
                        else
                            saveName = diagramName.sub(/(\.\w+)$/, '_1\1') # set version to _1
                        end
                    end
                else
                    # Diagram cannot be saved, it will become not editable
                    saveName = nil
                end

                if attach
                    filename = attach.diskfile
                else
                    filename = RedmineDrawio::Macros.imagePath('defaultImage'+diagramExt)
                end

                if attach && RedmineDrawio::Macros.pdf?(self.controller)
                  url = download_named_attachment_url(attach, attach.filename, :only_path => true )
                  return ActionController::Base.helpers.image_tag(url, :style => "#{inlineStyle}")
                end

                if RedmineDrawio::Macros.svg? diagramName
                    diagram = File.read(filename, mode: 'rb')
                    return RedmineDrawio::Macros.encapsulateSvg(RedmineDrawio::Macros.adaptSvg(diagram, size), inlineStyle, diagramName, title, saveName, false)
                elsif RedmineDrawio::Macros.png? diagramName
                    diagram = File.read(filename, mode: 'rb')
                    # if png, encode image and remove newlines (required by Internet Explorer)
                    diagram = Base64.encode64(diagram).gsub("\n", '')
                    return RedmineDrawio::Macros.encapsulatePng(diagram, inlineStyle, diagramName, title, saveName, false)
                else
                    diagram = File.read(filename, mode: 'r')
                    tb = []
                    tb << 'pages'    unless options[:page].blank?
                    tb << 'layers'   unless layers.blank?
                    tb << 'zoom'     if zoom
                    tb << 'lightbox' if lightbox

                    toolbar = if tb.empty? then nil else tb.join(' ') end
                    #style   = if size then 'style="max-width:'+size+'px;"' else "" end

                    # https://desk.draw.io/support/solutions/articles/16000042542-embed-html
                    # https://desk.draw.io/support/solutions/articles/16000042544-embed-mode
                    graphOpts = {
                        'highlight'      => hilight,
                        'nav'            => false,
                        'edit'           => '_blank',
                        'lightbox'       => lightbox,
                        'resize'         => true,
                        'auto-fit'       => true,
                        'editable'       => false,
                        'tooltips'       => true,
                        'zoom'           => initialZoom/100.0,
                        'page'           => page,
                        'layers'         => if layers == '*' then nil else layers end,
                        'toolbar-nohide' => (not tbautohide),
                        'toolbar'        => toolbar,
                        'xml'            => diagram
                    }
                    return RedmineDrawio::Macros.encapsulateXml(graphOpts, inlineStyle, diagramName, title, saveName, false)
                end
            end
        end

        if Redmine::Plugin.installed?(:redmine_dmsf)
            Redmine::WikiFormatting::Macros.register do
                desc <<EOF
Macro for embedding www.draw.io diagrams stored as DMSF documents. Example usage:

{{drawio_dmsf(myDiagram[, ...options...])}}

The diagram is drawn from the DMSF document myDiagram.png(diagram esported as png+xml);
if the attachment does not exists a default diagram wil be drawn. Double click it to start
editing.

Supported diagrams format are:
* png: diagram exported as png+xml (embedded source diagram)
* svg: diagram exported as svg+xml (embedded source diagram)
* xml: classic diagram xml source
* drawio: same ax xml

The diagram name can contain a path. For example:

{{drawio_dmsf(path/to/folder/myDiagram.svg)}}

will create/edit the document myDiagram.svg in the DMSF folder path/to/folder of
the current project (the folder must exists).

options:
size=number     : forced width of the diagram image; a bare number is in pixels,
                  append 'px' for pixels or '%' for a percentage (e.g. 300, 300px, 50%)

options specific for diagrams in XML format:
tbautohide=true : show the toolbar only when the mouse is over the diagram
hilight=#0000ff : color to hilight hyperlinks
layers=false    : enable layer selector (only for multi-layer diagrams)
page=false      : enable page control (only for multi-page diagrams)
zoom=false      : enable zoom controls
lightbox=false  : enable lightbox usage
EOF

                macro :drawio_dmsf do |obj, args|
                    return "«Please save content first»" unless obj
                    return "«Drawio diagrams are available only in issues and wiki pages»" unless obj.is_a?(WikiContent) or obj.is_a?(Issue) or obj.is_a?(Journal)

                    args, options = extract_macro_options(args, :size, :hilight, :tbautohide, :lightbox, :zoom, :initialZoom, :page, :layers)
                    diagramName   = RedmineDrawio::Macros.strip_non_filename_chars(args.first).force_encoding("UTF-8")

                    return "«Please set a diagram name»".html_safe unless diagramName
                    return "«Only png, svg, xml, and drawio diagram formats are supported»".html_safe unless diagramName =~ /.*(\.(png|svg|xml|drawio))?$/i
                    return "svg diagrams are disabled by the administrator" unless DrawioSettings.svg_enabled? || not(diagramName =~ /.*\.svg$/i)

                    # Add an extension, if missing
                    diagramName += ".png" if File.extname(diagramName.strip) == ""
                    diagramExt  = File.extname(diagramName.strip)

                    # Defauls
                    hilight     = "#0000ff"
                    tbautohide  = true
                    lightbox    = false
                    size        = nil
                    page        = 0
                    layers      = ''
                    zoom        = false
                    initialZoom = 100

                    size        = RedmineDrawio::Macros.normalize_dimension(options[:size]) unless options[:size].blank?
                    # parameters checkings
                    hilight     = options[:hilight]            unless options[:hilight].blank?
                    tbautohide  = options[:tbautohide].to_bool unless options[:tbautohide].blank?
                    lightbox    = options[:lightbox].to_bool   unless options[:lightbox].blank?
                    zoom        = options[:zoom].to_bool       unless options[:zoom].blank?
                    initialZoom = options[:initialZoom].to_i   unless options[:initialZoom].blank?
                    page        = options[:page].to_i          unless options[:page].blank?
                    layers      = options[:layers]             unless options[:layers].blank?

                    inlineStyle = ""
                    inlineStyle = "width:#{size};" if size

                    if obj.is_a?(WikiContent)
                        container = obj.page
                        title     = container.title
                        project   = container.wiki.project
                        canEdit   = User.current.allowed_to?(:edit_wiki_pages, @project)
                    elsif obj.is_a?(Journal)
                        container = obj
                        title     = nil # not necessary
                        project   = container.project
                        canEdit   = container.editable_by?(User.current)
                    else
                        container = obj
                        title     = nil # not necessary
                        project   = container.project
                        canEdit   = container.editable?(User.current)
                    end

                    # Search the DMSF folder containing the diagram
                    folderName = File.dirname(diagramName)
                    folder     = RedmineDrawio::Helpers::DrawioDmsfHelper.deep_folder_search(project, folderName)

                    # Search the document in DMSF
                    file = DmsfFile.find_file_by_name project, folder, File.basename(diagramName)

                    if canEdit
                        # Diagram and document are editable
                        saveName = RedmineDrawio::Macros.dmsf_save_name project, diagramName
                    else
                        # Diagram cannot be saved, it will become not editable
                        saveName = nil
                    end

                    if file
                        # Document exists, read content
                        if file.last_revision.respond_to?(:disk_file)
                            diagram = File.read(file.last_revision.disk_file, mode: 'rb')
                        else
                            diagram = file.last_revision.file.download
                        end
                        canEdit = canEdit && User.current && User.current.allowed_to?(:file_manipulation, file.project)
                    else
                        # Document does not exists: use a predefined diagram to start editing
                        filename = RedmineDrawio::Macros.imagePath('defaultImage'+diagramExt)
                        diagram  = File.read(filename, mode: 'rb')
                        canEdit  = canEdit && User.current && User.current.allowed_to?(:file_manipulation, project)
                    end

                    if file && RedmineDrawio::Macros.pdf?(self.controller)
                        member = Member.find_by(user_id: User.current.id, project_id: file.project.id)
                        filename = file.last_revision.formatted_name(member)
                        url = static_dmsf_file_url(file, filename, :only_path => true)
                        return ActionController::Base.helpers.image_tag(url, :style => "#{inlineStyle}")
                    end

                    if RedmineDrawio::Macros.svg? diagramName
                        return RedmineDrawio::Macros.encapsulateSvg(RedmineDrawio::Macros.adaptSvg(diagram, size), inlineStyle, diagramName, title, saveName, true)
                    elsif RedmineDrawio::Macros.png? diagramName
                        # if png, encode image and remove newlines (required by Internet Explorer)
                        diagram = Base64.encode64(diagram).gsub("\n", '')
                        return RedmineDrawio::Macros.encapsulatePng(diagram, inlineStyle, diagramName, title, saveName, true)
                    else
                        tb = []
                        tb << 'pages'    unless options[:page].blank?
                        tb << 'layers'   unless layers.blank?
                        tb << 'zoom'     if zoom
                        tb << 'lightbox' if lightbox

                        toolbar = if tb.empty? then nil else tb.join(' ') end
                        #style   = if size then 'style="max-width:'+size+'px;"' else "" end

                        graphOpts = {
                            'highlight'      => hilight,
                            'nav'            => false,
                            'edit'           => '_blank',
                            'lightbox'       => lightbox,
                            'resize'         => true,
                            'auto-fit'       => true,
                            'editable'       => false,
                            'tooltips'       => true,
                            'zoom'           => initialZoom/100.0,
                            'page'           => page,
                            'layers'         => if layers == '*' then nil else layers end,
                            'toolbar-nohide' => (not tbautohide),
                            'toolbar'        => toolbar,
                            'xml'            => diagram
                        }
                        return RedmineDrawio::Macros.encapsulateXml(graphOpts, inlineStyle, diagramName, title, saveName, true)
                    end
                end
            end
        end

        # HTML elements that never have content: the HTML parser accepts them self-closed.
        HTML_VOID_ELEMENTS = %w(area base br col embed hr img input link meta source track wbr).freeze

        class << self
            def dmsf_version
                Redmine::Plugin.find(:redmine_dmsf).version
            end

            def dmsf_save_name(project, diagramName)
                if dmsf_use_project_names?
                    Rails.logger.error "dmsf_version=#{RedmineDrawio::Macros.dmsf_version}"

                    if RedmineDrawio::Macros.dmsf_version <= '1.5.8'
                        # Prior to DMSF 1.5.9 project names cannot be used for folder names
                        "#{project.id}/#{diagramName}"
                    elsif RedmineDrawio::Macros.dmsf_version <= '1.6.0'
                        # DMSF 1.5.9+ can use project name as folder
                        "#{project.name} -#{project.id}-/#{diagramName}"
                    elsif RedmineDrawio::Macros.dmsf_version <= '2.4.4'
                        # With DMSF 1.6.1+ the path is changed
                        "#{project.name} #{project.id}/#{diagramName}"
                    else
                        # DMSF path is changed again
                        "[#{DmsfFolder.get_valid_title(project.name)} #{project.id}]/#{diagramName}"
                    end
                else
                    return "#{project.identifier}/#{diagramName}" if RedmineDrawio::Macros.dmsf_version <= '2.4.4'

                    "[#{project.identifier}]/#{diagramName}"
                end
            end

            def dmsf_use_project_names?
                value = Setting.plugin_redmine_dmsf['dmsf_webdav_use_project_names']
                value.to_i.positive? || value == 'true'
            end

            def imagePath(defaultImage)
                File.expand_path(File.join(File.dirname(__FILE__), '../../spec', defaultImage))
            end

            # Normalize the size macro option into a CSS dimension.
            # A bare number is interpreted as pixels (backward compatibility),
            # an explicit 'px' or '%' suffix is preserved.
            # Returns nil for blank or invalid values.
            def normalize_dimension(value)
                return nil if value.nil?

                value = value.to_s.strip
                return nil unless value =~ /\A\d+(?:\.\d+)?(?:px|%)?\z/i

                value =~ /(?:px|%)\z/i ? value : "#{value}px"
            end

            def adaptSvg(svg, size = nil)
                # Drop what precedes the <svg> element (XML declaration, DOCTYPE): a
                # fragment would keep it as visible text above the diagram
                svg = svg.sub(/\A.*?(?=<svg[\s>])/m, '')
                # Parse SVG as XML to sanitize XSS vectors
                doc = Nokogiri::XML::DocumentFragment.parse(svg)
                sanitizeSvg(doc)
                # The SVG is inlined in an HTML page, where HTML elements (inside
                # <foreignObject>) are not closed by `/>`: an empty `<div/>` would
                # swallow the rest of the page. Keep empty elements open/closed, except
                # void ones such as <br/>, which `</br>` would turn into a second <br>.
                doc.xpath('.//*[not(node())]').each do |node|
                    next if HTML_VOID_ELEMENTS.include?(node.name.downcase)

                    node.add_child(Nokogiri::XML::Text.new('', doc.document))
                end
                localSvg = doc.to_s
                # Work only on the root <svg ...> tag, so that the attributes of
                # the inner elements (e.g. <rect width="...">) are never touched.
                localSvg = localSvg.sub(/<svg\b[^>]*>/) do |tag|
                    # Adapt SVG to make it resizable
                    tag = tag.sub(/\A<svg\b/, '<svg preserve_aspect_ratio="xMaxYMax meet"') unless svg =~ /.* preserve_aspect_ratio=.*/
                    tag = tag.sub(/\A<svg\b/, '<svg style="max-width:100%"')
                    # Add a viewBox, if missing
                    unless tag =~ /\bviewBox="/
                        w = tag[/(?<![-\w])width="([0-9]+)(?:px)?"/, 1]
                        h = tag[/(?<![-\w])height="([0-9]+)(?:px)?"/, 1]
                        tag = tag.sub(/\A<svg\b/, "<svg viewBox=\"0 0 #{w} #{h}\"") if w && h
                    end

                    # Fix width, if forced
                    if size
                        if tag =~ /(?<![-\w])width="[^"]*"/
                            tag = tag.sub(/(?<![-\w])width="[^"]*"/, "width=\"#{size}\"")
                        else
                            tag = tag.sub(/\A<svg\b/, "<svg width=\"#{size}\"")
                        end
                    elsif tag !~ /(?<![-\w])width="[^"]*"/
                        # no forced size and no width attribute: try to extract it from the viewBox
                        w = tag[/\bviewBox="[0-9.+-]+ [0-9.+-]+ ([0-9.+-]+) /, 1]
                        tag = tag.sub(/\A<svg\b/, "<svg width=\"#{w}px\"") if w
                    end

                    # Remove the height, so that the space at the top and bottom is
                    # eliminated and the aspect ratio is preserved when the size is forced
                    tag = tag.sub(/\s+(?<![-\w])height="[^"]*"/, '') if size

                    tag
                end

                localSvg
            end

            # Elements an SVG diagram may contain: SVG shapes, text, gradients, filters and
            # the XHTML that diagrams.net puts in foreignObject for labels. Anything else
            # (script, animate, set, iframe, object, embed, ...) is removed with its content.
            SVG_ALLOWED_ELEMENTS = %w[
                svg g defs desc title metadata symbol use switch style
                path rect circle ellipse line polyline polygon text tspan textpath image
                lineargradient radialgradient stop pattern clippath mask marker
                filter feblend fecolormatrix fecomponenttransfer fecomposite feconvolvematrix
                fediffuselighting fedisplacementmap fedistantlight fedropshadow feflood
                fefunca fefuncb fefuncg fefuncr fegaussianblur feimage femerge femergenode
                femorphology feoffset fepointlight fespecularlighting fespotlight fetile feturbulence
                foreignobject
                div span p br b strong i em u s strike sub sup font a ul ol li dl dt dd
                table thead tbody tfoot tr td th caption col colgroup hr pre code blockquote
                h1 h2 h3 h4 h5 h6 img
                small big center tt ins del mark kbd samp var cite q mjx-container
            ].freeze
            # Attributes that hold a URL: the href of a link keeps fragments, http(s), mailto,
            # relative URLs and data: images, the others load what they refer to
            SVG_URL_ATTRIBUTES = %w[href src action formaction background poster data].freeze
            # Attributes that hold a list of URLs: a diagram needs none
            SVG_URL_LISTS = %w[srcset ping].freeze
            SVG_SAFE_URL = %r{\A(?:\#|https?:|mailto:|data:image/(?:png|jpe?g|gif|webp);|[^:]*\z)}i
            # What a diagram may load: its own parts, and images and fonts it carries itself
            SVG_OWN_URL  = %r{\A(?:\#|data:image/(?:png|jpe?g|gif|webp|svg\+xml)[;,])}i
            SVG_FONT_URL = %r{\Adata:(?:font/|application/(?:x-)?font-)}i
            SVG_UNSAFE_CSS = /javascript:|vbscript:|expression\s*\(|behavior\s*:|-moz-binding/i
            # CSS functions that load a URL given as a string
            SVG_CSS_LOADERS = %w[src image image-set -webkit-image-set].freeze
            # The at-rules a style sheet keeps: groups of rules, and rules without a selector
            SVG_CSS_GROUPS = %w[media supports container layer].freeze
            SVG_CSS_RULES  = %w[font-face keyframes -webkit-keyframes].freeze
            # Classes by which the scripts of diagrams.net and of this plugin find their own elements
            SVG_SCRIPT_CLASS = /\A(?:mx|ge[A-Z]|drawio)/

            def sanitizeSvg(doc)
                # A browser reads comments, processing instructions and CDATA by other rules
                # than the XML parser. The text of a CDATA section, often a style sheet, stays.
                doc.traverse do |node|
                    if node.cdata?
                        node.replace(Nokogiri::XML::Text.new(node.content, doc.document))
                    elsif node.comment? || node.processing_instruction?
                        node.remove
                    end
                end
                doc.xpath('.//*').each do |node|
                    # The body around a label would give its attributes to the body of the page
                    node.name = 'div' if node.name.casecmp('body').zero?
                    if !SVG_ALLOWED_ELEMENTS.include?(node.name.downcase) ||
                       (node.name.casecmp('style').zero? && node.content =~ SVG_UNSAFE_CSS)
                        node.remove
                        next
                    end
                    link = node.name.casecmp('a').zero?
                    node.attribute_nodes.each do |attr|
                        name  = attr.name.downcase.split(':').last # xlink:href, with or without a bound prefix
                        # browsers ignore whitespace and control characters inside a scheme
                        value = attr.value.gsub(/[\x00-\x20\x7f]/, '')
                        # scripts of the page act on data-* attributes, a diagram needs none
                        if name.start_with?('on', 'data-') || SVG_URL_LISTS.include?(name) ||
                           (SVG_URL_ATTRIBUTES.include?(name) && value !~ (link && name == 'href' ? SVG_SAFE_URL : SVG_OWN_URL)) ||
                           # <use> copies its target into the page: only from the diagram itself
                           (node.name.casecmp('use').zero? && name == 'href' && !value.start_with?('#')) ||
                           (name == 'style' && attr.value =~ SVG_UNSAFE_CSS)
                            attr.remove
                        elsif name == 'class'
                            attr.value = attr.value.split.grep_v(SVG_SCRIPT_CLASS).join(' ')
                        elsif name != 'content' && (css = ownCss(attr.value)) != attr.value
                            # fill, filter, mask, ... hold a CSS value as well
                            name == 'style' ? attr.value = css : attr.remove
                        end
                    end
                end
                scopeStyles(doc)
                doc
            end

            # Limits the style sheets in a diagram to the diagram: inlined in the page, they
            # apply to all of it
            def scopeStyles(doc)
                root   = doc.element_children.first
                styles = doc.xpath('.//*').select { |node| node.name.casecmp('style').zero? }
                return if styles.empty?

                scope = 'dg_'+('a'..'z').to_a.shuffle[0,8].join
                doc.element_children.each { |node| node['class'] = [node['class'], scope].compact.join(' ') }
                styles.each do |node|
                    node.content = scopeRules(Crass::Parser.new(ownCssTokens(node.content)).consume_rules(:top_level => true), scope)
                end
                # In a label, a browser does not decode &gt; in a style sheet: put them in the root
                return if styles.none? { |node| node.content =~ /[<>&]/ }

                styles.reverse_each { |node| root.prepend_child(node.unlink) }
            end

            def scopeRules(rules, scope)
                rules.map do |rule|
                    # without a block there is nothing to limit (@import, @namespace, ...)
                    next if rule[:block].nil?

                    prelude = rule[:prelude]
                    if rule[:node] == :qualified_rule
                        # a nested rule can select outside the diagram
                        next if rule[:block].any? { |node| node[:node] == :simple_block && node[:start] == '{' }

                        "#{scopeSelectors(prelude, scope)}{#{Crass::Parser.stringify(rule[:block])}}"
                    elsif SVG_CSS_GROUPS.include?(rule[:name].downcase)
                        group = scopeRules(Crass::Parser.new(rule[:block]).consume_rules, scope)
                        "@#{rule[:name].downcase} #{Crass::Parser.stringify(prelude)}{#{group}}"
                    elsif SVG_CSS_RULES.include?(rule[:name].downcase)
                        "@#{rule[:name].downcase} #{Crass::Parser.stringify(prelude)}{#{Crass::Parser.stringify(rule[:block])}}"
                    end
                end.compact.join("\n")
            end

            # Adds the scope to what each selector selects, without a change of its specificity
            def scopeSelectors(prelude, scope)
                prelude.slice_when { |node, _| node[:node] == :comma }.map do |selector|
                    comma = selector.pop if selector.last[:node] == :comma
                    selector.pop while selector.any? && selector.last[:node] == :whitespace
                    pseudo = selector.each_index.find do |i|
                        following = selector[i + 1]
                        next if selector[i][:node] != :colon || following.nil?

                        # the root of the diagram, not that of the page
                        if following[:node] == :ident && following[:value].casecmp('root').zero? && (i.zero? || selector[i - 1][:node] != :colon)
                            selector[i, 2] = [{ :node => :delim, :raw => '.' }, { :node => :ident, :raw => scope }]
                            next
                        end
                        following[:node] == :colon ||
                            (following[:node] == :ident && following[:value] =~ /\A(?:before|after|first-line|first-letter)\z/i)
                    end || selector.size
                    "#{Crass::Parser.stringify(selector[0...pseudo])}:where(.#{scope},.#{scope} *)" \
                        "#{Crass::Parser.stringify(selector[pseudo..-1])}#{',' if comma}"
                end.join
            end

            # The CSS without the addresses that a diagram may not load
            def ownCss(css)
                return css unless css =~ /\\|url|src|image/i

                tokens = Crass::Tokenizer.tokenize(css, :preserve_comments => true)
                own    = ownCssTokens(tokens)
                own == tokens ? css : Crass::Parser.stringify(own)
            end

            # A browser ignores a declaration with an unknown function
            def ownCssTokens(css)
                tokens = css.is_a?(String) ? Crass::Tokenizer.tokenize(css) : css
                tokens.each_with_index.flat_map do |token, i|
                    removed = { :node => :function, :value => 'removed', :raw => 'removed(' }
                    case token[:node]
                    when :url, :bad_url
                        next token if token[:node] == :url && ownUrl?(token[:value])

                        [removed, { :node => :')', :raw => ')' }]
                    when :function
                        name = token[:value].downcase
                        next removed if SVG_CSS_LOADERS.include?(name)
                        next token unless name == 'url'

                        j = i + 1
                        j += 1 while tokens[j] && [:whitespace, :comment].include?(tokens[j][:node])
                        tokens[j] && tokens[j][:node] == :string && ownUrl?(tokens[j][:value]) ? token : removed
                    else
                        token
                    end
                end
            end

            def ownUrl?(url)
                url = url.gsub(/[\x00-\x20\x7f]/, '')
                url.match?(SVG_OWN_URL) || url.match?(SVG_FONT_URL)
            end

            # The attributes in which drawioEditor.js finds what to edit
            def editorAttributes(diagramName, title, saveName, isDmsf)
                {
                    'data-drawio-file'     => saveName,
                    'data-drawio-original' => diagramName,
                    'data-drawio-page'     => js_safe(title),
                    'data-drawio-dmsf'     => isDmsf
                }
            end

            def htmlAttributes(attributes)
                attributes.map { |name, value| " #{name}=\"#{ERB::Util.html_escape(value)}\"" }.join
            end

            def encapsulateSvg(svg, inlineStyle, diagramName, title, saveName, isDmsf)
                editor   = ""
                tooltip  = ""
                style    = ""
                style    = " style='#{inlineStyle}'" unless inlineStyle.blank?

                unless saveName.nil?
                    editor   = htmlAttributes(editorAttributes(diagramName, title, saveName, isDmsf))
                    tooltip  = " title='#{ERB::Util.html_escape(::I18n.t(:drawio_edit_hint))}'"
                    style    = " style='#{inlineStyle}cursor:pointer'"
                end

                if DrawioSettings.svg_enabled?
                    "<span class='drawioDiagram'#{style}#{tooltip}#{editor}>#{svg.force_encoding("UTF-8")}</span>".html_safe
                else
                    "<span class='drawioDiagram'#{style}#{tooltip}#{editor}><img src='data:image/svg+xml;base64,#{Base64.strict_encode64(svg.force_encoding("UTF-8"))}'></span>".html_safe
                end
            end

            def encapsulatePng(png, inlineStyle, diagramName, title, saveName, isDmsf)
                if saveName.nil?
                    return ActionController::Base.helpers.image_tag("data:image/png;charset=utf-8;base64,#{png}",
                                    :alt   => "Diagram #{diagramName}",
                                    :class => "drawioDiagram",
                                    :style => "#{inlineStyle}")
                else
                    return ActionController::Base.helpers.image_tag("data:image/png;charset=utf-8;base64,#{png}",
                                    :alt        => "Diagram #{diagramName}",
                                    :title      => ::I18n.t(:drawio_edit_hint),
                                    :class      => "drawioDiagram",
                                    :style      => "#{inlineStyle}cursor:pointer;",
                                    **editorAttributes(diagramName, title, saveName, isDmsf))
                end
            end

            def encapsulateXml(graphOpts, inlineStyle, diagramName, title, saveName, isDmsf)
                randomId = 'dg_'+('a'..'z').to_a.shuffle[0,8].join

                editor   = ""

                unless saveName.nil?
                    editor = htmlAttributes(editorAttributes(diagramName, title, saveName, isDmsf))
                    # Diagram is editable, add toolbar declarations for editing
                    graphOpts['toolbar'] = "#{graphOpts['toolbar']} edit"
                    graphOpts['toolbar-buttons'] = {
                        'edit' => {
                            'title'   => ::I18n.t(:button_edit),
                            'handler' => randomId, # see onDrawioViewerLoad in drawioEditor.js
                            'image'   => 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABUAAAAVCAQAAAADHm0dAAAAbUlEQVQoz93NoRGAMBAAwXNIZCQlUEZKoQRkOqAESqAEJBIZiURGYh/DhKjPS4bTO3Pw2TwrK2MdOhKCIAQdtkD/4KTBwEGX8aVBQQq86LDErgZfbIAKHayw4bTOvRXCZIUQM9x1CBtCZMbzi25WtlGUbURavAAAAABJRU5ErkJggg==',
                        }
                    }
                end

                tag = "<div id=\"#{randomId}\" class=\"mxgraph\"#{editor} data-mxgraph=\"#{CGI::escapeHTML(JSON.generate(graphOpts))}\"></div>".html_safe

                return tag if inlineStyle.empty?

                return "<div style=\"#{inlineStyle}\">#{tag}</div>".html_safe
            end

            def svg?(diagramName)
                diagramName =~ /\.svg$/i
            end

            def png?(diagramName)
                diagramName =~ /\.png$/i
            end

            def strip_non_filename_chars(filename)
                # Replace directory separator from \ to /
                filename = filename.gsub(/\\/, '/')
                return filename.gsub(/[\x00:*?"'<>|,;]/, '_') if Gem.win_platform?
                # *nix
                filename.gsub(/[,;|"']/, '_')
            end

            def js_safe(string)
                string.gsub(/'/){ %q(\') } if string
                ''
            end

            def pdf?(controller)
                return false if controller.is_a?(Mailer) || controller.nil?

                controller.params[:format]
            end

        end
    end
end
