require "tui"
require "../ticket_repository"
require "../git_user"
require "./ticket_table_source"
require "./comments_view"
require "./hint_overlay"
require "./confirm_dialog"
require "./note_draft"
require "./note_edit_draft"
require "./ticket_show_view"
require "./details_pane_view"
require "./forms"
require "./board_view"
require "./refreshable_table"

module Tkx::Tui
  # Wires every screen (ticket list, ticket show, ticket detail/edit,
  # new-ticket form, add-note form, delete confirmation, help) into one
  # Runtime/NavStack app. Screen-specific state (the ticket currently
  # open, an in-progress "new ticket" draft, a pending delete) lives on
  # the App instance rather than on the widgets themselves, since only
  # App knows which of the app-global key bindings ('n', 'd', 'f', 't',
  # 'i', 'm', 'a', 'e', 's', 'c', 'r') apply to whatever's currently on
  # top of the NavStack -- 'e'/'d' mean "edit/delete note" only while the
  # comments pane has focus on the Edit screen (see #comments_focused?),
  # "delete ticket" for 'd' otherwise; 'a' means "add note" both there and
  # on the Show screen (see #on_show_page?), since Show has no separate
  # comments pane to focus. 's'/'c' change status (start/close, mirroring
  # Commands::Status) only from the Show screen, and only when the
  # ticket's current status makes that particular transition valid (see
  # #change_status/#status_action_hint). 'r' is mutually exclusive by
  # screen, same as 's': reload the list or the board from disk
  # (#reload_screen, also what automatic refresh runs), reopen the ticket
  # on the Show screen (#reopen_ticket) -- see #handle_reload_or_reopen_char. 'f'/'t'/'i'/'m' are the list
  # screen's four filter dimensions (status/tags/type/assignee -- see
  # TicketTableSource), 'm' being a plain on/off toggle rather than a
  # picker since "assigned to me" only ever has one meaningful value.
  # Opening a ticket is a two-step flow: table Enter
  # pushes a read-only Show screen (#show_ticket), and Enter again from
  # there pushes the editable HSplit (#open_detail) on top of it -- see
  # #on_show_page?/#on_detail_page? for how App tells the two apart.
  #
  # Show screens can chain: the Show screen's Details pane lets you
  # Enter a related ticket to open ITS Show screen on top of the current
  # one, so Esc must unwind back through exactly the tickets visited, not
  # straight to the root list. @show_stack tracks one ShowContext per
  # such screen, in nav-stack order (see #on_pop_to).
  class App
    DEFAULT_REFRESH = 2.seconds

    ACCENT_BORDER = TUI::Style.new(fg: TUI.color(:yellow))
    MUTED_BORDER  = TUI::Style.new(fg: TUI.color(:gray))

    # Share of the Show screen's width given to the Details/linked-issues
    # pane -- a ratio (not a fixed column count) so both panes grow and
    # shrink together across terminal resizes, same convention as
    # #open_detail's form/comments split (see #show_ticket).
    DETAILS_PANE_RATIO = 0.35

    # One entry per ticket-viewing Show screen currently on the nav
    # stack. `depth` is @nav.size right after `page` was pushed --
    # #on_pop_to unwinds a context once the real nav stack drops below
    # that depth again, so returning from a related ticket's Show screen
    # restores the previous one exactly, not the root list. `details_window`
    # always exists now (the Details pane always has at least the ticket's
    # own metadata, even with zero relations) -- see #show_ticket.
    private class ShowContext
      getter ticket : Tkx::Ticket
      getter page : TUI::Widget
      getter main_window : TUI::Window
      getter details_window : TUI::Window
      property active_pane = :main
      getter depth : Int32

      def initialize(@ticket, @page, @main_window, @details_window, @depth)
      end
    end

    # `refresh_interval` is how often the list/board are reloaded when
    # something outside this process changed a ticket file (nil or zero
    # turns automatic refresh off; 'r' always refreshes by hand).
    def initialize(@repository : Tkx::TicketRepository, @refresh_interval : Time::Span? = DEFAULT_REFRESH)
      @screen = TUI::Screen.new
      @list_source = TicketTableSource.new(@repository)
      @table = RefreshableTable.new(@list_source)
      @fingerprint = ""

      list_window = TUI::Window.full_screen(@screen, @table)
      list_window.border_style = TUI::Style.new(fg: TUI.color(:blue))
      @list_page = HintOverlay.new(list_window.as(TUI::Widget), -> { list_hint })

      @nav = TUI::NavStack(TUI::Widget).new(@list_page.as(TUI::Widget))

      @creating = nil.as(NewTicketDraft?)
      @creating_page = nil.as(TUI::Widget?)
      @show_stack = [] of ShowContext
      @board_view = nil.as(BoardView?)
      @detail_comments = nil.as(CommentsView?)
      @detail_form_host = nil.as(TUI::Form::Host(Tkx::Ticket)?)
      @detail_comments_window = nil.as(TUI::Window?)
      @detail_page = nil.as(TUI::Widget?)
      @detail_active_pane = :form
      @pending_confirm = nil.as((-> Nil)?)
      @pending_editor_commit = nil.as((-> Nil)?)
      @pending_editor_page = nil.as(TUI::Widget?)

      @table.on_activate = ->(index : Int32) { show_ticket(@list_source.item_at(index)); nil }

      @runtime = TUI::Runtime.new(@screen, @nav, ->(ev : TUI::KeyEvent) { handle_key(ev); nil })
    end

    def run : Nil
      start_auto_refresh
      @runtime.run
    end

    # Polls the repository's fingerprint from a background fiber and
    # reloads whichever screen is on top when it changes -- so tickets
    # edited through the CLI (e.g. by an agent) show up without a keypress.
    # Crystal fibers are cooperative on a single thread, so this fiber only
    # ever runs while the main loop is idle waiting for input (or at a rare
    # I/O yield); it never interleaves with a render. Only the list and the
    # board refresh themselves -- a ticket open in the Show/edit screens is
    # left alone so an in-progress edit is never replaced under the user.
    private def start_auto_refresh : Nil
      interval = @refresh_interval
      return if interval.nil? || interval <= Time::Span.zero

      @fingerprint = @repository.fingerprint
      spawn(name: "tkx-auto-refresh") do
        loop do
          sleep interval
          begin
            auto_refresh
          rescue
            # A file vanishing mid-poll or a half-written ticket: skip this
            # tick, the next poll will see the settled state.
          end
        end
      end
    end

    # A poll that found nothing new does nothing; otherwise it does exactly
    # what pressing 'r' does (#reload_screen), then repaints since no
    # keypress is going to trigger a render.
    private def auto_refresh : Nil
      return if @repository.fingerprint == @fingerprint

      @runtime.render_now if reload_screen
    end

    private def list_hint : String
      tags = @list_source.tag_filter
      tag_label = tags.empty? ? "All" : tags.to_a.sort.join(',')
      types = @list_source.type_filter
      type_label = types.empty? ? "All" : types.to_a.sort.join(',')
      mine_label = @list_source.assignee_filter.empty? ? "mine" : "mine[on]"
      " n:new  d:delete  b:board  f:filter[#{@list_source.status_filter_label}]  t:tags[#{tag_label}]  " \
      "i:type[#{type_label}]  m:#{mine_label}  r:reload  ?:help  q:quit"
    end

    private def handle_key(ev : TUI::KeyEvent) : Nil
      current = @nav.current
      return if handle_confirm_dialog_key(ev, current)

      if current.is_a?(TUI::Popup)
        @nav.pop
        return
      end

      toggle_pane_focus_on_tab(ev, current)

      consumed = current.handle_key(ev)
      return if consumed

      dispatch_global_key(ev, current, consumed)
    end

    # ConfirmDialog intercepts every key itself (not just 'y'/'Y') so an
    # in-progress confirmation can't leak keys through to whatever's
    # underneath -- returns true once it's consumed the key, so #handle_key
    # never falls through to the normal per-screen/global handling below.
    private def handle_confirm_dialog_key(ev : TUI::KeyEvent, current : TUI::Widget) : Bool
      return false unless current.is_a?(ConfirmDialog)

      @nav.pop
      if ev.key == TUI::Key::Char && (ev.char == 'y' || ev.char == 'Y')
        @pending_confirm.try &.call
      end
      @pending_confirm = nil
      true
    end

    # HSplit's own Tab-bound KeyMenu (below, via current.handle_key)
    # already toggles which pane routes subsequent keys -- but its
    # active-pane state is private, and by the time it's readable back
    # out (via Widget#focused?) the render that should show it has
    # already happened, always one frame late. Toggling our own
    # parallel flag here, synchronously with this same keypress, keeps
    # the border colors in lockstep with HSplit's real toggle with no
    # lag. Guarded to the detail page (or the topmost Show page) itself
    # so a stray Tab on a sub-screen (e.g. add-note) can't desync it.
    private def toggle_pane_focus_on_tab(ev : TUI::KeyEvent, current : TUI::Widget) : Nil
      if ev.key == TUI::Key::Tab && current == @detail_page
        @detail_active_pane = @detail_active_pane == :form ? :comments : :form
        apply_detail_focus_colors
      elsif ev.key == TUI::Key::Tab && (ctx = current_show_context) && current == ctx.page
        ctx.active_pane = ctx.active_pane == :main ? :details : :main
        apply_show_focus_colors(ctx)
      end
    end

    private def dispatch_global_key(ev : TUI::KeyEvent, current : TUI::Widget, consumed : Bool) : Nil
      case ev.key
      when TUI::Key::Esc
        if (commit = @pending_editor_commit) && current == @pending_editor_page
          commit.call
          @pending_editor_commit = nil
          @pending_editor_page = nil
        end
        @runtime.handle_esc(consumed) { on_pop_to(@nav.size) }
      when TUI::Key::Enter
        edit_from_show if on_show_page?
      when TUI::Key::Char
        handle_global_char(ev.char)
      else
        # no other key carries an app-global binding
      end
    end

    # Only clear detail/create context once Esc has bubbled all the way
    # back to the root list screen -- e.g. leaving the "add note"
    # sub-screen (nav size 3 -> 2) must NOT forget which ticket's show/
    # detail pages it's returning to. Unwinds @show_stack first and
    # separately from that -- it pops exactly as many ShowContexts as Esc
    # has actually popped past (possibly zero, e.g. leaving "add note"),
    # so returning from a related ticket's Show screen to the one that
    # opened it keeps that earlier context intact.
    private def on_pop_to(nav_size : Int32) : Nil
      while (ctx = @show_stack.last?) && nav_size < ctx.depth
        @show_stack.pop
      end

      if nav_size == 1
        @creating = nil
        @creating_page = nil
        clear_detail_context
      end
      refresh_list
      reload_board
    end

    # Returning from a ticket opened off the board (or from any sub-screen
    # on top of it) must show that ticket's latest status/estimate.
    private def reload_board : Nil
      board = @board_view
      board.reload if board && @nav.current == board
    end

    private def clear_detail_context : Nil
      @detail_comments = nil
      @detail_form_host = nil
      @detail_comments_window = nil
      @detail_page = nil
    end

    private def current_show_context : ShowContext?
      @show_stack.last?
    end

    private def current_ticket : Tkx::Ticket?
      current_show_context.try(&.ticket)
    end

    private def handle_global_char(char : Char) : Nil
      case char
      when 'q'                then exit
      when '?'                then show_help
      when 'n'                then create_ticket
      when 'b'                then open_board
      when 'f', 't', 'i', 'm' then handle_filter_char(char)
      when 's', 'c', 'r'      then handle_status_char(char)
      when 'd'                then handle_delete_char
      when 'a'                then add_note
      when 'e'                then handle_edit_char
      end
    end

    private def handle_filter_char(char : Char) : Nil
      case char
      when 'f' then cycle_filter
      when 't' then open_tag_filter
      when 'i' then open_type_filter
      when 'm' then toggle_assigned_to_me
      end
    end

    private def handle_status_char(char : Char) : Nil
      case char
      when 's' then handle_save_or_start_char
      when 'c' then close_ticket
      when 'r' then handle_reload_or_reopen_char
      end
    end

    # Mutually exclusive by screen, same convention as
    # #handle_save_or_start_char: 'r' reloads the list or the board from
    # disk (picking up tickets created/edited outside this TUI), and
    # reopens the current ticket from the Show screen -- each guards itself
    # via #reload_screen/#on_show_page?.
    private def handle_reload_or_reopen_char : Nil
      reload_screen
      reopen_ticket
    end

    # The single reload path, shared by the 'r' key and automatic refresh so
    # they can never behave differently: reloads whichever of the board or
    # the list is on top (keeping the selection on the same ticket) and
    # remembers the disk state it just loaded. Returns false, doing nothing,
    # on any other screen -- an open ticket or form is never replaced under
    # the user. The fingerprint is read before loading so a change landing
    # mid-reload is picked up by the next poll instead of being lost.
    private def reload_screen : Bool
      fingerprint = @repository.fingerprint
      board = @board_view

      if board && @nav.current == board
        board.reload
      elsif on_list_screen?
        refresh_list
      else
        return false
      end

      @fingerprint = fingerprint
      true
    end

    # Mutually exclusive by screen ('s' is "save & create" while a new
    # ticket draft is open, "start" from the Show screen otherwise), so
    # trying both unconditionally is safe -- each guards itself via
    # #on_create_page?/#on_show_page?.
    private def handle_save_or_start_char : Nil
      save_new_ticket
      start_ticket
    end

    private def handle_delete_char : Nil
      if comments_focused?
        confirm_delete_note
      elsif on_list_screen? || on_detail_page? || on_show_page?
        confirm_delete
      end
    end

    private def handle_edit_char : Nil
      if comments_focused?
        edit_note
      elsif on_create_page?
        edit_new_ticket_description
      elsif on_detail_page? && @detail_active_pane == :form
        edit_body
      end
    end

    # 'a'/'e'/'d'/'n'/'f' all act on whatever's selected in the list,
    # show, or detail screen -- gated on being exactly on one of those
    # pages (not merely on @detail_model/@creating being set) so a stray
    # keystroke on a *sub*-screen pushed on top (add-note, edit-note,
    # create-ticket, each in Form::Host's nav mode before Enter starts
    # editing their one field) can never be misread as one of these
    # global bindings -- e.g. typing "verified" while editing a note
    # contains an 'e', which must not re-open another edit-note form.
    private def on_detail_page? : Bool
      @nav.current == @detail_page
    end

    private def on_show_page? : Bool
      ctx = current_show_context
      !ctx.nil? && @nav.current == ctx.page
    end

    private def comments_focused? : Bool
      on_detail_page? && @detail_active_pane == :comments
    end

    # Same reasoning as #on_detail_page? -- guards 's' and 'e' so a
    # stray keystroke on a sub-screen pushed on top of "New Ticket" (the
    # edit-description screen itself) can't be misread as "save &
    # create" and abandon whatever's being typed.
    private def on_create_page? : Bool
      @nav.current == @creating_page
    end

    private def on_list_screen? : Bool
      @nav.size == 1
    end

    private def show_help : Nil
      help = TUI::Popup.centered(@screen, "Help",
        "Enter:open  n:new  d:delete  b:board  f:filter  t:tag filter  i:type filter  m:assigned to me  " \
        "r:reload  " \
        "/:search  s:sort  " \
        "(ticket) Tab:switch pane  Enter:edit/open relation  a:add note  " \
        "s:start  c:close  r:reopen  d:delete  " \
        "(board) h/l:column  j/k:card  H/L:move phase  K/J:reorder  +/-:estimate  " \
        "(edit) Tab:switch pane  e:edit body  (comments) a:add  e:edit  d:delete  Esc:back  q:quit")
      help.border_style = TUI::Style.new(fg: TUI.color(:magenta))
      @nav.push(help.as(TUI::Widget))
    end

    # 'b' from the list screen: push the kanban board. Enter on a card
    # opens that ticket's Show screen on top of it (see #show_ticket); Esc
    # unwinds back to the board, then to the list.
    private def open_board : Nil
      return unless on_list_screen?

      board = BoardView.full_screen(@screen, @repository)
      board.on_activate = ->(ticket : Tkx::Ticket) { show_ticket(ticket); nil }
      @board_view = board
      @runtime.push(board.as(TUI::Widget))
    end

    private def cycle_filter : Nil
      return unless on_list_screen?

      @list_source.cycle_status_filter!
      @table.reload
    end

    # Standalone use of the same DropdownPicker/MultiOptionListView
    # machinery Form::Host#open_dropdown drives for multi-select form
    # fields -- no Form::Host involved here, just @screen/@nav directly.
    private def open_tag_filter : Nil
      return unless on_list_screen?

      options = @list_source.all_tags.map { |tag| TUI::FormEnumOption.new(tag, tag) }
      result = TUI::DropdownPicker.centered_multi(@screen, "Filter by Tags", options, @list_source.tag_filter)
      result[:list].on_confirm = ->(selected : Set(String)) {
        @list_source.set_tag_filter!(selected)
        @table.reload
        @nav.pop
        nil
      }
      @nav.push(result[:window].as(TUI::Widget))
    end

    # Same shape as #open_tag_filter, but over TicketTableSource#all_types
    # (every type actually in use, not the edit form's fixed TYPE_OPTIONS
    # -- see TicketTableSource#all_types) so a free-form type set via the
    # CLI or by hand still shows up as a selectable filter value.
    private def open_type_filter : Nil
      return unless on_list_screen?

      options = @list_source.all_types.map { |type| TUI::FormEnumOption.new(type, type) }
      result = TUI::DropdownPicker.centered_multi(@screen, "Filter by Type", options, @list_source.type_filter)
      result[:list].on_confirm = ->(selected : Set(String)) {
        @list_source.set_type_filter!(selected)
        @table.reload
        @nav.pop
        nil
      }
      @nav.push(result[:window].as(TUI::Widget))
    end

    # Plain on/off toggle rather than a picker (unlike tags/type) -- there's
    # only one meaningful value to filter by, the current git user (see
    # Tkx::GitUser). No-ops rather than filtering to blank-assignee
    # tickets if git has no configured user.name.
    private def toggle_assigned_to_me : Nil
      return unless on_list_screen?
      me = Tkx::GitUser.name
      return if me.empty?

      @list_source.set_assignee_filter!(@list_source.assignee_filter.empty? ? me : "")
      @table.reload
    end

    private def refresh_list : Nil
      @list_source.refresh!
      @table.reload_keeping_selection
    end

    # Read-only first stop for the table's Enter (see the table wiring in
    # #initialize) and also reachable from an existing Show screen's
    # Details pane (see the on_activate wiring below). Always an HSplit of
    # the ticket's own TicketShowView (body and comments in one continuous
    # scroll) and a DetailsPaneView (metadata + every related ticket,
    # Jira's right sidebar) -- the Details pane always has at least the
    # ticket's own metadata to show, even with zero relations, so there's
    # no full-screen-only fallback here. Entering a row in the Details
    # pane recurses into this same method for that ticket, pushing a new
    # ShowContext on top of the current one (see the class comment).
    private def show_ticket(ticket : Tkx::Ticket) : Nil
      by_id = @repository.index

      show_view = TicketShowView.new(-> { ticket })
      main_window = TUI::Window.full_screen(@screen, show_view)

      details_source = DetailsPaneSource.new(ticket, by_id)
      details_view = DetailsPaneView.new(details_source)
      details_window = TUI::Window.full_screen(@screen, details_view)

      # left_ratio (not a fixed left_width) so both panes scale with the
      # terminal instead of the details pane staying pinned to one column
      # count -- metadata and long related-ticket titles get genuinely
      # more room on a wide terminal. bordered: false hides the HSplit's
      # own divider, since main_window/details_window already draw their
      # own borders.
      hsplit = TUI::HSplit.full_screen(@screen, main_window.as(TUI::Widget), details_window.as(TUI::Widget), left_ratio: 1.0 - DETAILS_PANE_RATIO, bordered: false)
      page = HintOverlay.new(hsplit.as(TUI::Widget), -> { show_hint })

      details_view.on_activate = ->(index : Int32) {
        if id = details_source.row_at(index).id
          by_id[id]?.try { |related_ticket| show_ticket(related_ticket) }
        end
        nil
      }

      @runtime.push(page.as(TUI::Widget))

      context = ShowContext.new(ticket, page.as(TUI::Widget), main_window, details_window, @nav.size)
      @show_stack << context
      apply_show_focus_colors(context)
    end

    # Keeps the Show screen's two panes' border colors in sync with
    # `ctx.active_pane` (toggled alongside HSplit's own Tab handling --
    # see #handle_key) -- same reasoning as #apply_detail_focus_colors.
    private def apply_show_focus_colors(ctx : ShowContext) : Nil
      set_pane_borders(ctx.active_pane == :main, ctx.main_window, ctx.details_window)
    end

    # 'a'/'d'/Enter each mean something different depending on which pane
    # is focused -- shown here so the hint text never drifts from what
    # actually happens (mirrors #detail_hint). The Details pane always
    # exists now (see #show_ticket), so "Tab:switch pane" is always shown.
    # The status shortcut shown (if any) always matches the one
    # #change_status would actually accept for this ticket's current
    # status.
    private def show_hint : String
      ctx = current_show_context
      status_hint = status_action_hint(ctx.try(&.ticket))

      if ctx.try(&.active_pane) == :details
        " ↑↓:select  Enter:open ticket  Tab:switch pane  a:add note  d:delete ticket  Esc:back"
      else
        " Enter:edit  Tab:switch pane  #{status_hint}a:add note  d:delete ticket  Esc:back"
      end
    end

    private def status_action_hint(ticket : Tkx::Ticket?) : String
      case ticket.try(&.status)
      when "open", "ready"         then "s:start  c:close  "
      when "in_progress", "review" then "c:close  "
      when "closed"                then "r:reopen  "
      else                              ""
      end
    end

    # Enter from the Show screen (see #handle_key) -- builds the editable
    # HSplit for the ticket Show already has open.
    private def open_detail : Nil
      ticket = current_ticket
      return unless ticket

      # form_host is a plain Widget (not a Scrollable, and always draws
      # its own border with no way to suppress it) so it can't be hosted
      # in a TUI::SplitWindow, which only accepts two Scrollables -- an
      # HSplit of two independently-bordered panes is what's available
      # here. Each pane's border color tracks which one is currently
      # focused (see #apply_detail_focus_colors); bordered: false hides
      # HSplit's own divider, since both panes already draw their own.
      popup_host = TUI::Form::Host.popup_host(@screen, @nav)
      fields = fields_with_expanded_description(Tkx::Tui::FormBuilder.new(@repository).ticket_edit_fields(ticket))
      form_host = TUI::Form::Host.full_screen(@screen, fields, ticket, popup_host, ticket.id)

      comments_view = CommentsView.new(@repository, ticket.id)
      comments_window = TUI::Window.full_screen(@screen, comments_view)

      # left_ratio (not a fixed left_width) so the form/comments split
      # stays 60/40 across a terminal resize while this screen is open,
      # rather than the two panes keeping whatever absolute widths were
      # computed the moment this screen opened.
      hsplit = TUI::HSplit.full_screen(@screen, form_host.as(TUI::Widget), comments_window.as(TUI::Widget), left_ratio: 0.6, bordered: false)

      page = HintOverlay.new(hsplit.as(TUI::Widget), -> { detail_hint })

      @detail_comments = comments_view
      @detail_form_host = form_host
      @detail_comments_window = comments_window
      @detail_page = page.as(TUI::Widget)
      @detail_active_pane = :form
      apply_detail_focus_colors

      @runtime.push(page.as(TUI::Widget))
    end

    private def edit_from_show : Nil
      open_detail
    end

    # Keeps each detail-screen pane's border color in sync with
    # @detail_active_pane (toggled alongside HSplit's own Tab handling --
    # see #handle_key) so Tab visibly swaps which pane looks focused
    # instead of leaving both panes statically colored forever.
    private def apply_detail_focus_colors : Nil
      form_host = @detail_form_host
      comments_window = @detail_comments_window
      return unless form_host && comments_window

      set_pane_borders(@detail_active_pane == :form, form_host, comments_window)
    end

    # Applies the ACCENT/MUTED border-style convention shared by the Show
    # and detail screens' two-pane layouts: whichever pane is focused gets
    # ACCENT_BORDER, the other gets MUTED_BORDER.
    private def set_pane_borders(primary_focused : Bool, primary, secondary) : Nil
      primary.border_style = primary_focused ? ACCENT_BORDER : MUTED_BORDER
      secondary.border_style = primary_focused ? MUTED_BORDER : ACCENT_BORDER
    end

    # 'a'/'e'/'d' each mean something different depending on which pane
    # is focused (see #comments_focused?/#handle_global_char) -- shown
    # here so the hint text never drifts from what actually happens.
    private def detail_hint : String
      if @detail_active_pane == :comments
        " a:add note  e:edit note  d:delete note  Esc:back"
      else
        " e:edit body  d:delete ticket  Esc:back"
      end
    end

    private def create_ticket : Nil
      return unless on_list_screen?

      draft = NewTicketDraft.new
      popup_host = TUI::Form::Host.popup_host(@screen, @nav)
      fields = fields_with_expanded_description(Tkx::Tui::FormBuilder.new(@repository).new_ticket_fields)
      host = TUI::Form::Host.full_screen(@screen, fields, draft, popup_host, "New Ticket")
      host.border_style = TUI::Style.new(fg: TUI.color(:cyan))
      page = HintOverlay.new(host.as(TUI::Widget), -> { " e:edit description  s:save & create  Esc:cancel" })

      @creating = draft
      @creating_page = page.as(TUI::Widget)
      @runtime.push(page.as(TUI::Widget))
    end

    private def save_new_ticket : Nil
      return unless on_create_page?
      draft = @creating
      return unless draft

      opts = Tkx::Ticket::Options.new
      opts.title = draft.title
      opts.description = draft.description
      opts.issue_type = draft.type
      opts.priority = draft.priority
      opts.assignee = draft.assignee
      opts.tags = draft.tags
      opts.parent = draft.parent
      @repository.create(opts)

      @creating = nil
      @creating_page = nil
      @runtime.pop
      refresh_list
    end

    # Full-screen single-piece-of-markdown editor shared by #edit_body,
    # #edit_new_ticket_description, #add_note, and #edit_note -- these
    # never had more than one field, so Form::Host's field-navigation
    # machinery (built for stepping between several fields) had nothing
    # to add; MarkdownEdit also live-highlights Markdown syntax as you
    # type, matching how the same text renders read-only elsewhere (e.g.
    # TicketShowView/CommentsView). MarkdownEdit leaves Esc unhandled (no
    # Form::Host commit step in between), so it falls through to App's
    # own global Esc case -- @pending_editor_commit/@pending_editor_page
    # are how that case knows to save `editor.value` via `on_commit`
    # before popping this page, collapsing the old two-step "Esc:save,
    # Esc again:back" into a single Esc.
    private def open_markdown_editor(title : String, initial_text : String, border_style : TUI::Style, hint : String, on_commit : String -> Nil) : Nil
      editor = TUI::MarkdownEdit.new(initial_text)
      editor.title = title
      window = TUI::Window.full_screen(@screen, editor)
      window.border_style = border_style
      page = HintOverlay.new(window.as(TUI::Widget), -> { " Enter:newline  Esc:#{hint}" })

      @pending_editor_commit = -> { on_commit.call(editor.value); nil }
      @pending_editor_page = page.as(TUI::Widget)

      @runtime.push(page.as(TUI::Widget))
    end

    # 'e' on the ticket form's form pane opens this full-screen editor
    # directly -- reading the body comfortably is already covered by the
    # ticket-level Show screen (#show_ticket/TicketShowView) one level up
    # the nav stack, so there's no need for a second read-only detour
    # here. Edits Ticket#body (every section except "## Notes"), not just
    # the untitled intro paragraph Ticket#description covers.
    private def edit_body : Nil
      model = current_ticket
      return unless model

      open_markdown_editor("Edit Body", model.body, ACCENT_BORDER, "save & back", ->(v : String) {
        model.body = v
        @repository.save(model)
        nil
      })
    end

    # Same shape as #edit_body, for the in-progress "New Ticket" draft
    # instead of a persisted ticket.
    private def edit_new_ticket_description : Nil
      draft = @creating
      return unless draft

      open_markdown_editor("Edit Description", draft.description, ACCENT_BORDER, "commit & back", ->(v : String) {
        draft.description = v
        nil
      })
    end

    # 's'/'c'/'r' from the Show screen -- mirrors Commands::Status's
    # start/close/reopen, mutating the same Ticket object TicketShowView
    # already renders (see #show_ticket) so the header picks up the new
    # status on next render with no separate reload, same as #edit_body.
    # Each only fires when the ticket's current status makes it a valid
    # transition (see #status_action_hint, which keeps the footer hint in
    # sync with whichever one that is). Immediately follows up with the
    # same "add note" prompt #a opens (see #add_note) -- status changes are
    # usually worth a word on why, but leaving it blank and hitting Esc
    # skips it via NoteDraft's own no-op-on-empty convention.
    private def start_ticket : Nil
      change_status({"open", "ready"}, "in_progress", "Started -- Add Note")
    end

    private def close_ticket : Nil
      change_status({"open", "ready", "in_progress", "review"}, "closed", "Closed -- Add Note")
    end

    private def reopen_ticket : Nil
      change_status({"closed"}, "open", "Reopened -- Add Note")
    end

    private def change_status(valid_from : Enumerable(String), to : String, note_title : String) : Nil
      return unless on_show_page?
      ticket = current_ticket
      return unless ticket
      return unless valid_from.includes?(ticket.status)

      ticket.status = to
      @repository.save(ticket)
      add_note(note_title)
    end

    # Reachable from both the Edit screen (comments pane focused) and the
    # Show screen (#on_show_page?) -- Edit's CommentsView needs an
    # explicit #reload to pick up the new note (see @detail_comments).
    # TicketShowView instead reads notes off `model` itself on every
    # render, but NoteDraft appends the note to its own fresh copy of the
    # ticket loaded straight from the repository (see NoteDraft#text=),
    # not to `model` -- so `model.notes` has to be explicitly refreshed
    # here too, or the Show screen would keep showing the old note list
    # until the ticket's re-opened. `title` lets #change_status reuse this
    # same prompt-and-skip-if-blank flow for its own "why did the status
    # change" note, worded for that transition.
    private def add_note(title : String = "Add Note") : Nil
      return unless comments_focused? || on_show_page?
      model = current_ticket
      return unless model

      comments = @detail_comments
      draft = NoteDraft.new(@repository, model.id, -> {
        comments.try &.reload
        model.notes = @repository.find!(model.id).notes
        nil
      })
      open_markdown_editor(title, "", TUI::Style.new(fg: TUI.color(:magenta)), "save note & back", ->(v : String) {
        draft.text = v
        nil
      })
    end

    private def confirm_delete : Nil
      ticket = target_for_delete
      return unless ticket

      from_show = !current_show_context.nil?

      @pending_confirm = -> {
        @repository.delete(ticket.id)
        if from_show
          until on_list_screen?
            @runtime.pop
          end
          @show_stack.clear
          clear_detail_context
        end
        refresh_list
        nil
      }

      dialog = ConfirmDialog.centered(@screen, "Delete ticket?", "#{ticket.id}: #{ticket.title}")
      @nav.push(dialog.as(TUI::Widget))
    end

    private def edit_note : Nil
      model = current_ticket
      comments = @detail_comments
      return unless model && comments

      note = comments.selected_note
      index = comments.selected_index
      return unless note && index

      draft = NoteEditDraft.new(@repository, model.id, index, note.body, -> { comments.reload; nil })
      open_markdown_editor("Edit Note", draft.text, TUI::Style.new(fg: TUI.color(:magenta)), "save & back", ->(v : String) {
        draft.text = v
        nil
      })
    end

    private def confirm_delete_note : Nil
      model = current_ticket
      comments = @detail_comments
      return unless model && comments

      note = comments.selected_note
      index = comments.selected_index
      return unless note && index

      @pending_confirm = -> {
        notes = model.notes
        notes.delete_at(index) if index < notes.size
        model.notes = notes
        @repository.save(model)
        comments.reload
        nil
      }

      preview = note.body.split('\n').first? || ""
      dialog = ConfirmDialog.centered(@screen, "Delete comment?", "#{note.timestamp}: #{preview}")
      @nav.push(dialog.as(TUI::Widget))
    end

    # Grows the "Body"/"Description" field (whichever `fields` has --
    # ticket_edit_fields calls it "Body" now that it edits the whole body,
    # new_ticket_fields still calls it "Description" for the pre-creation
    # draft) to fill whatever vertical space the other (fixed-size) fields
    # in `fields` leave over in the current terminal, instead of the
    # arbitrary fixed row count baked into ticket_edit_fields/
    # new_ticket_fields at build time (Form.define's `rows:` is evaluated
    # once when those fields are built, long before a Screen -- and its
    # size -- exists). Recomputed fresh each time a form opens, since
    # FieldSpec has no setter of its own (records are immutable) --
    # #copy_with builds the one changed field anew rather than mutating it
    # in place.
    private def fields_with_expanded_description(fields : Array(TUI::Form::FieldSpec(M))) : Array(TUI::Form::FieldSpec(M)) forall M
      idx = fields.index { |field| field.label == "Body" || field.label == "Description" }
      return fields unless idx

      fixed_rows = fields.each_with_index.sum { |field, i| i == idx ? 0 : field.rows }
      available = (@screen.rows - 1) - 2 - fixed_rows

      expanded = fields.dup
      expanded[idx] = expanded[idx].copy_with(rows: [available, 3].max)
      expanded
    end

    private def target_for_delete : Tkx::Ticket?
      if model = current_ticket
        model
      elsif index = @table.selected_index
        @list_source.item_at(index)
      end
    end
  end
end
