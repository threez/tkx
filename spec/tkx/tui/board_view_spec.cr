require "../../spec_helper"
require "../../../src/tkx/tui/board_view"

private def key(char : Char) : TUI::KeyEvent
  TUI::KeyEvent.new(TUI::Key::Char, char)
end

private def view_for(dir : String) : {Tkx::Tui::BoardView, Tkx::Adapters::Filesystem::TicketRepository}
  repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
  {Tkx::Tui::BoardView.new(repo, 1, 1, 120, 20), repo}
end

describe Tkx::Tui::BoardView do
  it "opens on the first phase that has cards, not an empty backlog" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "In review", status: "review")
      TkxSpec.create_ticket(dir, "b-0002", "Done one", status: "closed")

      view, _ = view_for(dir)
      view.current_ticket.try(&.id).should eq("b-0001")
    end
  end

  it "has no current ticket on an empty board" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      view, _ = view_for(dir)
      view.current_ticket.should be_nil
    end
  end

  it "keeps the selection on the same ticket when #reload finds it moved" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "First")
      TkxSpec.create_ticket(dir, "b-0002", "Second")
      view, _ = view_for(dir)

      view.handle_key(key('j')).should be_true
      view.current_ticket.try(&.id).should eq("b-0002")

      TkxSpec.set_status(dir, "b-0002", "review") # changed behind the board's back, e.g. by the CLI
      view.reload
      view.current_ticket.try(&.id).should eq("b-0002")
    end
  end

  it "falls back to the old position when the selected ticket disappears" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "First")
      TkxSpec.create_ticket(dir, "b-0002", "Second")
      view, _ = view_for(dir)
      view.handle_key(key('j'))

      File.delete(TkxSpec.ticket_path(dir, "b-0002"))
      view.reload
      view.current_ticket.try(&.id).should eq("b-0001")
    end
  end

  it "picks up tickets added after it was built" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "First")
      view, _ = view_for(dir)

      TkxSpec.create_ticket(dir, "b-0002", "Second")
      view.reload
      view.handle_key(key('j')).should be_true
      view.current_ticket.try(&.id).should eq("b-0002")
    end
  end

  it "moves the selected card to the next phase and saves it" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "Sized", status: "ready", estimate: 3)
      view, repo = view_for(dir)

      view.handle_key(key('L')).should be_true
      repo.find!("b-0001").status.should eq("in_progress")
      view.current_ticket.try(&.id).should eq("b-0001") # the cursor follows the card
    end
  end

  it "refuses to move an unestimated card into ready and says why" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "Unsized")
      view, repo = view_for(dir)

      view.handle_key(key('L')).should be_true
      repo.find!("b-0001").status.should eq("open")
      view.status_hint.should contain("needs an estimate")

      view.handle_key(key('j')) # any further key clears the message
      view.status_hint.should_not contain("needs an estimate")
    end
  end

  it "changes the estimate with + and - and clears it below the smallest value" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "Sized", estimate: 2)
      view, repo = view_for(dir)

      view.handle_key(key('+'))
      repo.find!("b-0001").estimate.should eq(3)
      view.handle_key(key('-'))
      view.handle_key(key('-'))
      repo.find!("b-0001").estimate.should eq(1)
      view.handle_key(key('-'))
      repo.find!("b-0001").estimate.should be_nil
    end
  end

  it "leaves 'r' unconsumed so the app's single reload path handles it" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "b-0001", "One")
      view, _ = view_for(dir)
      view.handle_key(key('r')).should be_false
    end
  end
end
