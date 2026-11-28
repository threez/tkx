require "../../spec_helper"
require "../../../src/tkx/tui/details_pane_view"

private def ticket(content : String) : Tkx::Ticket
  Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model
end

private def plain_texts(source : Tkx::Tui::DetailsPaneSource) : Array(String)
  (0...source.size).map { |i| TUI::Term.strip_ansi(source.row_at(i).text) }
end

describe Tkx::Tui::DetailsPaneSource do
  describe "Details block" do
    it "always renders the ticket's own metadata, even with zero relations" do
      target = ticket("---\nid: a-0001\nstatus: open\npriority: 1\nassignee: alex\ncreated: 2026-01-01T00:00:00Z\n---\n# Lonely\n")
      by_id = {"a-0001" => target}

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      texts = plain_texts(source)

      texts[0].should eq("Status: open")
      texts[1].should eq("Priority: 1")
      texts[2].should eq("Type: ")
      texts[3].should eq("Assignee: alex")
      texts[4].should eq("Created: 2026-01-01T00:00:00Z")
      source.size.should eq(6) # 5 fields + trailing blank separator, no relations at all
    end

    it "adds an Estimate row only when the ticket is estimated" do
      sized = ticket("---\nid: a-0001\nstatus: open\nestimate: 5\n---\n# Sized\n")
      plain_texts(Tkx::Tui::DetailsPaneSource.new(sized, {"a-0001" => sized})).should contain("Estimate: 5 pts")

      unsized = ticket("---\nid: a-0002\nstatus: open\n---\n# Unsized\n")
      plain_texts(Tkx::Tui::DetailsPaneSource.new(unsized, {"a-0002" => unsized})).none?(&.starts_with?("Estimate")).should be_true
    end

    it "adds a Tags row only when the ticket has tags" do
      target = ticket("---\nid: a-0001\nstatus: open\ntags: [a, b]\n---\n# Tagged\n")
      by_id = {"a-0001" => target}

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      plain_texts(source).should contain("Tags: a, b")
    end

    it "omits the Tags row when the ticket has none" do
      target = ticket("---\nid: a-0001\nstatus: open\n---\n# Untagged\n")
      by_id = {"a-0001" => target}

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      plain_texts(source).none?(&.starts_with?("Tags:")).should be_true
    end

    it "still shows Details rows first even when the ticket has relations" do
      target = ticket("---\nid: a-0001\nstatus: open\ndeps: [a-0002]\n---\n# Target\n")
      dep = ticket("---\nid: a-0002\nstatus: open\n---\n# Alpha\n")
      by_id = {target, dep}.each_with_object({} of String => Tkx::Ticket) { |ticket, hash| hash[ticket.id] = ticket }

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      plain_texts(source)[0].should eq("Status: open")
    end
  end

  describe "relation sections" do
    it "omits empty sections and orders Parent/Depends On/Blocking/Children/Linked" do
      target = ticket("---\nid: a-0001\nstatus: open\nparent: a-0000\ndeps: [a-0002]\nlinks: [a-0003]\n---\n# Target\n")
      parent = ticket("---\nid: a-0000\nstatus: open\n---\n# Parent\n")
      dep = ticket("---\nid: a-0002\nstatus: closed\n---\n# Dep\n")
      linked = ticket("---\nid: a-0003\nstatus: open\n---\n# Linked\n")
      blocker_of_target = ticket("---\nid: a-0004\nstatus: open\ndeps: [a-0001]\n---\n# Depends on target\n")
      child = ticket("---\nid: a-0005\nstatus: open\nparent: a-0001\n---\n# Child\n")

      by_id = {target, parent, dep, linked, blocker_of_target, child}.each_with_object({} of String => Tkx::Ticket) { |ticket, hash| hash[ticket.id] = ticket }

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      texts = plain_texts(source)
      headers = texts.select { |text| text.starts_with?("Parent (") || text.starts_with?("Depends On (") || text.starts_with?("Blocking (") || text.starts_with?("Children (") || text.starts_with?("Linked (") }

      headers.should eq(["Parent (1)", "Depends On (1)", "Blocking (1)", "Children (0/1 closed)", "Linked (1)"])

      ids = (0...source.size).compact_map { |i| source.row_at(i).id }
      ids.should eq(["a-0000", "a-0002", "a-0004", "a-0005", "a-0003"])
    end

    it "shows a Children section's closed/total progress across multiple children" do
      target = ticket("---\nid: a-0001\nstatus: open\n---\n# Target\n")
      closed_child = ticket("---\nid: a-0002\nstatus: closed\nparent: a-0001\n---\n# Closed\n")
      open_child = ticket("---\nid: a-0003\nstatus: open\nparent: a-0001\n---\n# Open\n")
      by_id = {target, closed_child, open_child}.each_with_object({} of String => Tkx::Ticket) { |ticket, hash| hash[ticket.id] = ticket }

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      plain_texts(source).should contain("Children (1/2 closed)")
    end

    it "colors each related ticket's status badge using TicketStyle's convention" do
      target = ticket("---\nid: a-0001\nstatus: open\ndeps: [a-0002]\n---\n# Target\n")
      dep = ticket("---\nid: a-0002\nstatus: closed\n---\n# Dep\n")
      by_id = {target, dep}.each_with_object({} of String => Tkx::Ticket) { |ticket, hash| hash[ticket.id] = ticket }

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      row = source.row_at(source.size - 1)
      row.id.should eq("a-0002")
      row.text.should contain(TUI::Term.apply(Tkx::Tui::TicketStyle.new(dep).status_style, "closed"))
    end

    it "renders a dangling relation id without crashing" do
      target = ticket("---\nid: a-0001\nstatus: open\ndeps: [a-missing]\n---\n# Target\n")
      by_id = {"a-0001" => target}

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      row = source.row_at(source.size - 1)
      row.id.should eq("a-missing")
      TUI::Term.strip_ansi(row.text).should eq("  a-missing [] ")
    end
  end

  describe "#reload (filter)" do
    it "narrows to matching child rows and drops a section header with no matches left, without touching the Details rows" do
      target = ticket("---\nid: a-0001\nstatus: open\ndeps: [a-0002, a-0003]\n---\n# Target\n")
      dep_a = ticket("---\nid: a-0002\nstatus: open\n---\n# Alpha\n")
      dep_b = ticket("---\nid: a-0003\nstatus: open\n---\n# Beta\n")
      by_id = {target, dep_a, dep_b}.each_with_object({} of String => Tkx::Ticket) { |ticket, hash| hash[ticket.id] = ticket }

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      details_rows = ["Status: open", "Priority: 2", "Type: ", "Assignee: ", "Created: ", ""]
      source.reload("alpha", :id)
      texts = plain_texts(source)

      texts[0, details_rows.size].should eq(details_rows)
      texts[details_rows.size..].should eq(["Depends On (2)", "  a-0002 [open] Alpha"])
    end

    it "drops every relation section when nothing matches, keeping only the Details rows" do
      target = ticket("---\nid: a-0001\nstatus: open\ndeps: [a-0002]\n---\n# Target\n")
      dep = ticket("---\nid: a-0002\nstatus: open\n---\n# Alpha\n")
      by_id = {target, dep}.each_with_object({} of String => Tkx::Ticket) { |ticket, hash| hash[ticket.id] = ticket }

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      details_only_size = 6 # 5 fields + trailing blank, no tags
      source.reload("nomatch", :id)

      source.size.should eq(details_only_size)
    end

    it "reverts to the full unfiltered list once the filter is cleared" do
      target = ticket("---\nid: a-0001\nstatus: open\ndeps: [a-0002]\n---\n# Target\n")
      dep = ticket("---\nid: a-0002\nstatus: open\n---\n# Alpha\n")
      by_id = {target, dep}.each_with_object({} of String => Tkx::Ticket) { |ticket, hash| hash[ticket.id] = ticket }

      source = Tkx::Tui::DetailsPaneSource.new(target, by_id)
      full_size = source.size
      source.reload("alpha", :id)
      source.reload("", :id)

      source.size.should eq(full_size)
    end
  end
end
