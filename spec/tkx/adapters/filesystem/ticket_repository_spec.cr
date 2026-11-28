require "../../../spec_helper"

describe Tkx::Adapters::Filesystem::TicketRepository do
  describe "#resolve_path / #resolve_id" do
    it "prefers an exact '<id>.md' match even when other files would also substring-match" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "abc", "Short ID ticket")
        TkxSpec.create_ticket(dir, "abc-1234", "Long ID ticket")

        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        File.basename(repo.resolve_path("abc"), ".md").should eq("abc")
      end
    end

    it "resolves a unique prefix/suffix/middle substring match" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "abc-1234", "Test ticket")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        repo.resolve_id("abc").should eq("abc-1234")
        repo.resolve_id("1234").should eq("abc-1234")
        repo.resolve_id("c-12").should eq("abc-1234")
      end
    end

    it "raises TicketNotFound when nothing matches" do
      TkxSpec.in_tmp_dir do |dir|
        Dir.mkdir_p(TkxSpec.tickets_dir(dir))
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        expect_raises(Tkx::TicketNotFound, "Error: ticket 'nonexistent' not found") do
          repo.resolve_path("nonexistent")
        end
      end
    end

    it "raises AmbiguousTicketId when 2+ substring matches exist and none is exact" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "abc-1234", "First")
        TkxSpec.create_ticket(dir, "abc-5678", "Second")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        expect_raises(Tkx::AmbiguousTicketId, "Error: ambiguous ID 'abc' matches multiple tickets") do
          repo.resolve_path("abc")
        end
      end
    end

    it "strips leading/trailing whitespace from the query before matching" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "abc-1234", "Test ticket")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        repo.resolve_id("  abc-1234  ").should eq("abc-1234")
      end
    end
  end

  describe "#find / #find!" do
    it "returns nil (not raising) for a non-existent id via #find" do
      TkxSpec.in_tmp_dir do |dir|
        Dir.mkdir_p(TkxSpec.tickets_dir(dir))
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        repo.find("nonexistent").should be_nil
      end
    end

    it "loads a Ticket for a resolvable id via #find!" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "abc-1234", "Test ticket")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        repo.find!("1234").id.should eq("abc-1234")
      end
    end
  end

  describe "#all / #index" do
    it "loads every ticket in the directory" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "a-0001", "First")
        TkxSpec.create_ticket(dir, "a-0002", "Second")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        repo.all.map(&.id).sort!.should eq(["a-0001", "a-0002"])
        repo.index.keys.sort!.should eq(["a-0001", "a-0002"])
      end
    end
  end

  describe "#ready / #blocked" do
    it "separates unblocked from blocked open tickets" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "r-0001", "Ready ticket")
        TkxSpec.create_ticket(dir, "r-0002", "Blocked ticket")
        TkxSpec.create_ticket(dir, "r-0003", "Blocker")
        TkxSpec.add_dep(dir, "r-0002", "r-0003")

        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        repo.ready.map(&.id).should contain("r-0001")
        repo.ready.map(&.id).should_not contain("r-0002")

        blocked_ids = repo.blocked.map { |(t, _)| t.id }
        blocked_ids.should contain("r-0002")
        blocked_ids.should_not contain("r-0001")
      end
    end
  end

  describe "#ready / #blocked with legacy statuses" do
    it "treats a legacy 'done' status the same as 'closed' when resolving a dependency" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "b-0001", "Legacy done dependency", status: "done")
        TkxSpec.create_ticket(dir, "b-0002", "Dependent")
        TkxSpec.add_dep(dir, "b-0002", "b-0001")

        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        repo.ready.map(&.id).should contain("b-0002")
        repo.blocked.map { |(t, _)| t.id }.should_not contain("b-0002")
      end
    end
  end

  describe "#fingerprint" do
    it "is stable while nothing changes" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "f-0001", "One")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        repo.fingerprint.should eq(repo.fingerprint)
      end
    end

    it "changes when a ticket is edited, added or removed" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "f-0001", "One")
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

        before_edit = repo.fingerprint
        TkxSpec.set_status(dir, "f-0001", "in_progress") # also changes the file size
        edited = repo.fingerprint
        edited.should_not eq(before_edit)

        TkxSpec.create_ticket(dir, "f-0002", "Two")
        added = repo.fingerprint
        added.should_not eq(edited)

        File.delete(TkxSpec.ticket_path(dir, "f-0002"))
        repo.fingerprint.should eq(edited)
      end
    end

    it "is empty for a repository with no tickets" do
      TkxSpec.in_tmp_dir do |dir|
        Dir.mkdir_p(TkxSpec.tickets_dir(dir))
        Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir)).fingerprint.should eq("")
      end
    end
  end

  describe "#create" do
    it "creates a ticket via the repository and returns it" do
      TkxSpec.in_tmp_dir do |dir|
        repo = Tkx::Adapters::Filesystem::TicketRepository.init(TkxSpec.tickets_dir(dir))
        opts = Tkx::Ticket::Options.new
        opts.title = "New ticket"

        ticket = repo.create(opts)
        ticket.title.should eq("New ticket")
        File.exists?(repo.path_for(ticket.id)).should be_true
      end
    end
  end

  describe "#dependency_graph" do
    it "resolves ids and reports cycles" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "g-0001", "One")
        TkxSpec.create_ticket(dir, "g-0002", "Two")
        TkxSpec.add_dep(dir, "g-0001", "g-0002")
        TkxSpec.add_dep(dir, "g-0002", "g-0001")

        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        graph = repo.dependency_graph(exclude_closed: true)
        graph.resolve("0001").should eq("g-0001")
        graph.cycles.size.should eq(1)
      end
    end
  end

  describe "#save" do
    it "persists a status change" do
      TkxSpec.in_tmp_dir do |dir|
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        TkxSpec.create_ticket(dir, "abc-1234", "Original")

        ticket = repo.find!("abc-1234")
        ticket.status = "closed"
        repo.save(ticket)

        repo.find!("abc-1234").status.should eq("closed")
      end
    end

    it "external_ref= round-trips through save" do
      TkxSpec.in_tmp_dir do |dir|
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        TkxSpec.create_ticket(dir, "abc-1234", "Ticket")

        ticket = repo.find!("abc-1234")
        ticket.external_ref.should eq("")
        ticket.external_ref = "gh-123"
        repo.save(ticket)

        repo.find!("abc-1234").external_ref.should eq("gh-123")
      end
    end

    it "body= replaces the whole body, persisted on save" do
      TkxSpec.in_tmp_dir do |dir|
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        TkxSpec.create_ticket(dir, "abc-1234", "Ticket")

        ticket = repo.find!("abc-1234")
        ticket.body.should eq("Description")
        ticket.body = "New body\n\n## Context\n\nMore detail"
        repo.save(ticket)

        repo.find!("abc-1234").body.should eq("New body\n\n## Context\n\nMore detail")
      end
    end

    it "parent= sets the parent field, persisted on save" do
      TkxSpec.in_tmp_dir do |dir|
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        TkxSpec.create_ticket(dir, "abc-1234", "Ticket")

        ticket = repo.find!("abc-1234")
        ticket.parent = "parent-001"
        repo.save(ticket)

        repo.find!("abc-1234").parent.should eq("parent-001")
      end
    end

    it "deps=/links= replace the whole array at once, persisted on save" do
      TkxSpec.in_tmp_dir do |dir|
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        TkxSpec.create_ticket(dir, "abc-1234", "Ticket")

        ticket = repo.find!("abc-1234")
        ticket.deps = ["dep-1", "dep-2"]
        ticket.links = ["link-1"]
        repo.save(ticket)

        reloaded = repo.find!("abc-1234")
        reloaded.deps.should eq(["dep-1", "dep-2"])
        reloaded.links.should eq(["link-1"])
      end
    end

    it "add_note appends a structured, timestamped note, persisted on save" do
      TkxSpec.in_tmp_dir do |dir|
        repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
        TkxSpec.create_ticket(dir, "abc-1234", "Ticket")

        ticket = repo.find!("abc-1234")
        ticket.add_note("First note")
        repo.save(ticket)

        reloaded = repo.find!("abc-1234")
        reloaded.notes.size.should eq(1)
        reloaded.notes[0].body.should eq("First note")
        repo.raw_content("abc-1234").should_not match(/\n{3,}/)
      end
    end
  end
end
