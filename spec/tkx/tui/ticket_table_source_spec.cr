require "../../spec_helper"
require "../../../src/tkx/tui/ticket_table_source"

private def titles(source : Tkx::Tui::TicketTableSource) : Array(String)
  (0...source.size).map { |i| source.item_at(i).title }
end

describe Tkx::Tui::TicketTableSource do
  describe "#all_tags" do
    it "returns the deduped, sorted union of every ticket's tags" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "One")
        TkxSpec.create_ticket(dir, "a-0002", "Two")
        TkxSpec.set_tags(dir, "a-0001", ["ui", "backend"])
        TkxSpec.set_tags(dir, "a-0002", ["backend", "ops"])

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.all_tags.should eq(["backend", "ops", "ui"])
      end
    end
  end

  describe "#set_tag_filter! / #reload" do
    it "matches only tickets that have every selected tag (AND semantics)" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Both tags")
        TkxSpec.create_ticket(dir, "a-0002", "One tag only")
        TkxSpec.create_ticket(dir, "a-0003", "No tags")
        TkxSpec.set_tags(dir, "a-0001", ["ui", "backend"])
        TkxSpec.set_tags(dir, "a-0002", ["ui"])

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.set_tag_filter!(Set{"ui", "backend"})
        source.reload("", :id)

        titles(source).should eq(["Both tags"])
      end
    end

    it "treats an empty tag filter as no filter at all" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "One")
        TkxSpec.create_ticket(dir, "a-0002", "Two")
        TkxSpec.set_tags(dir, "a-0001", ["ui"])

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.set_tag_filter!(Set(String).new)
        source.reload("", :id)

        titles(source).sort.should eq(["One", "Two"])
      end
    end

    it "composes with the status filter and substring search" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Open tagged", status: "open")
        TkxSpec.create_ticket(dir, "a-0002", "Closed tagged", status: "closed")
        TkxSpec.set_tags(dir, "a-0001", ["ui"])
        TkxSpec.set_tags(dir, "a-0002", ["ui"])

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.set_tag_filter!(Set{"ui"})
        source.cycle_status_filter! # "Active" -> "backlog" (open)
        source.reload("", :id)
        titles(source).should eq(["Open tagged"])

        source.reload("closed", :id)
        titles(source).should eq([] of String)
      end
    end
  end

  describe "#all_types" do
    it "returns the deduped, sorted union of every ticket's type" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "One")
        TkxSpec.create_ticket(dir, "a-0002", "Two")
        TkxSpec.create_ticket(dir, "a-0003", "Three")
        TkxSpec.set_type(dir, "a-0001", "bug")
        TkxSpec.set_type(dir, "a-0002", "feature")
        TkxSpec.set_type(dir, "a-0003", "bug")

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.all_types.should eq(["bug", "feature"])
      end
    end
  end

  describe "#set_type_filter! / #reload" do
    it "matches tickets whose type is any of the selected ones (OR semantics)" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "A bug")
        TkxSpec.create_ticket(dir, "a-0002", "A feature")
        TkxSpec.create_ticket(dir, "a-0003", "A chore")
        TkxSpec.set_type(dir, "a-0001", "bug")
        TkxSpec.set_type(dir, "a-0002", "feature")
        TkxSpec.set_type(dir, "a-0003", "chore")

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.set_type_filter!(Set{"bug", "feature"})
        source.reload("", :id)

        titles(source).sort.should eq(["A bug", "A feature"])
      end
    end

    it "treats an empty type filter as no filter at all" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "One")
        TkxSpec.create_ticket(dir, "a-0002", "Two")
        TkxSpec.set_type(dir, "a-0001", "bug")

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.set_type_filter!(Set(String).new)
        source.reload("", :id)

        titles(source).sort.should eq(["One", "Two"])
      end
    end
  end

  describe "#set_assignee_filter! / #reload" do
    it "matches only tickets assigned to the given name" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Mine")
        TkxSpec.create_ticket(dir, "a-0002", "Someone else's")
        TkxSpec.set_assignee(dir, "a-0001", "Alice")
        TkxSpec.set_assignee(dir, "a-0002", "Bob")

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.set_assignee_filter!("Alice")
        source.reload("", :id)

        titles(source).should eq(["Mine"])
      end
    end

    it "treats an empty assignee filter as no filter at all" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "One")
        TkxSpec.create_ticket(dir, "a-0002", "Two")
        TkxSpec.set_assignee(dir, "a-0001", "Alice")

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.set_assignee_filter!("")
        source.reload("", :id)

        titles(source).sort.should eq(["One", "Two"])
      end
    end
  end

  describe "#status_filter_label / default filter" do
    it "defaults to \"Active\" (open + in_progress), excluding closed" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Open one", status: "open")
        TkxSpec.create_ticket(dir, "a-0002", "In progress one", status: "in_progress")
        TkxSpec.create_ticket(dir, "a-0003", "Closed one", status: "closed")

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.status_filter_label.should eq("Active")

        source.reload("", :id)
        titles(source).sort.should eq(["In progress one", "Open one"])
      end
    end

    it "cycles Active -> each phase -> All -> Active" do
      TkxSpec.in_tmp_dir do |dir|
        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))

        labels = (0..7).map do
          label = source.status_filter_label
          source.cycle_status_filter!
          label
        end

        labels.should eq(["Active", "backlog", "ready", "in_progress", "review", "done", "All", "Active"])
      end
    end
  end

  describe "#reload (sort)" do
    it "sorts by :created chronologically" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Newest", created: "2024-03-01T00:00:00Z")
        TkxSpec.create_ticket(dir, "a-0002", "Oldest", created: "2024-01-01T00:00:00Z")
        TkxSpec.create_ticket(dir, "a-0003", "Middle", created: "2024-02-01T00:00:00Z")

        source = Tkx::Tui::TicketTableSource.new(Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)))
        source.reload("", :created)

        titles(source).should eq(["Oldest", "Middle", "Newest"])
      end
    end
  end
end
