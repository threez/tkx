require "./command"

module Tkx
  module Commands
    class Link < Command
      @[Register(usage: "link <id> <id> [id...]", summary: "Link tickets together (symmetric)")]
      def link : Int32
        return usage("link <id> <id> [id...]") if @args.size < 2

        tickets = @args.map { |arg| @repository.find!(arg) }
        ids = tickets.map(&.id)

        added_total = 0
        tickets.each_with_index do |ticket, i|
          others = [] of String
          ids.each_with_index { |oid, j| others << oid if j != i }

          new_ids = others.reject { |other_id| ticket.links.includes?(other_id) }
          added_total += new_ids.size
          next if new_ids.empty?

          new_ids.each { |other_id| ticket.add_link(other_id) }
          @repository.save(ticket)
        end

        if added_total == 0
          puts "All links already exist"
        else
          puts "Added #{added_total} link(s) between #{ids.size} tickets"
        end
        0
      end

      @[Register(usage: "unlink <id> <target-id>", summary: "Remove link between tickets")]
      def unlink : Int32
        return usage("unlink <id> <target-id>") if @args.size < 2

        ticket = @repository.find!(@args[0])
        target = @repository.find!(@args[1])

        unless ticket.links.includes?(target.id)
          puts "Link not found"
          return 1
        end

        ticket.remove_link(target.id)
        @repository.save(ticket)
        target.remove_link(ticket.id)
        @repository.save(target)

        puts "Removed link: #{ticket.id} <-> #{target.id}"
        0
      end
    end
  end
end
