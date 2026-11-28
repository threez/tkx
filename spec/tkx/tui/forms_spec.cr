require "../../spec_helper"
require "../../../src/tkx/tui/forms"

describe "Tkx::Tui::FormBuilder" do
  describe "#reference_options" do
    it "excludes the given id and formats each option as 'id: title'" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "First")
        TkxSpec.create_ticket(dir, "a-0002", "Second")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        options = Tkx::Tui::FormBuilder.new(repo).reference_options("a-0001")
        options.map(&.label).should eq(["a-0002: Second"])
        options.map(&.wire_value).should eq(["a-0002"])
      end
    end

    it "sorts by id" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0002", "Second")
        TkxSpec.create_ticket(dir, "a-0001", "First")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        options = Tkx::Tui::FormBuilder.new(repo).reference_options("")
        options.map(&.wire_value).should eq(["a-0001", "a-0002"])
      end
    end
  end

  describe "#ticket_edit_fields" do
    it "round-trips Parent/Depends On/Linked through their get/set lambdas" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Target")
        TkxSpec.create_ticket(dir, "a-0002", "Other one")
        TkxSpec.create_ticket(dir, "a-0003", "Other two")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        target = repo.find!("a-0001")
        fields = Tkx::Tui::FormBuilder.new(repo).ticket_edit_fields(target)
        by_label = fields.index_by(&.label)

        parent = by_label["Parent"]
        parent.get.call(target).should eq("")
        parent.set.call(target, "a-0002")
        target = repo.find!("a-0001")
        parent.get.call(target).should eq("a-0002")

        deps = by_label["Depends On"]
        deps.get.call(target).should eq("")
        deps.set.call(target, "a-0002,a-0003")
        target = repo.find!("a-0001")
        deps.get.call(target).should eq("a-0002,a-0003")

        links = by_label["Linked"]
        links.get.call(target).should eq("")
        links.set.call(target, "a-0003")
        target = repo.find!("a-0001")
        links.get.call(target).should eq("a-0003")

        ext_ref = by_label["External Ref"]
        ext_ref.get.call(target).should eq("")
        ext_ref.set.call(target, "gh-123")
        target = repo.find!("a-0001")
        ext_ref.get.call(target).should eq("gh-123")
      end
    end

    it "round-trips Estimate, and clears it again with the (none) option" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Target")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        target = repo.find!("a-0001")
        estimate = Tkx::Tui::FormBuilder.new(repo).ticket_edit_fields(target).index_by(&.label)["Estimate"]

        estimate.get.call(target).should eq("")
        estimate.set.call(target, "8")
        target = repo.find!("a-0001")
        target.estimate.should eq(8)
        estimate.get.call(target).should eq("8")

        estimate.set.call(target, "")
        repo.find!("a-0001").estimate.should be_nil
      end
    end

    it "offers (none) plus every Fibonacci estimate" do
      Tkx::Tui::ESTIMATE_OPTIONS.map(&.wire_value).should eq(["", "1", "2", "3", "5", "8", "13"])
    end

    it "shows Created but never persists edits to it -- it's read-only" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Target", created: "2024-01-01T00:00:00Z")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        target = repo.find!("a-0001")

        fields = Tkx::Tui::FormBuilder.new(repo).ticket_edit_fields(target)
        created = fields.index_by(&.label)["Created"]

        created.get.call(target).should eq("2024-01-01T00:00:00Z")
        created.set.call(target, "2099-01-01T00:00:00Z")

        reloaded = repo.find!("a-0001")
        reloaded.created.should eq("2024-01-01T00:00:00Z")
      end
    end

    it "excludes the target ticket from its own Parent/Depends On/Linked options" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "Target")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        target = repo.find!("a-0001")

        fields = Tkx::Tui::FormBuilder.new(repo).ticket_edit_fields(target)
        by_label = fields.index_by(&.label)

        parent_options = by_label["Parent"].dropdown_options
        parent_options.should_not be_nil
        parent_options.try(&.map(&.wire_value)).should eq([""])

        depends_on_options = by_label["Depends On"].dropdown_options
        depends_on_options.should_not be_nil
        depends_on_options.try(&.size).should eq(0)

        linked_options = by_label["Linked"].dropdown_options
        linked_options.should_not be_nil
        linked_options.try(&.size).should eq(0)
      end
    end
  end
end
