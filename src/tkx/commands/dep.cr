require "./command"

module Tkx
  module Commands
    class Dep < Command
      @[Register(name: "dep", usage: "dep <id> <dep-id>", summary: "Add dependency; 'dep tree [--full] <id>' shows the tree, 'dep cycle' finds cycles")]
      def run : Int32
        return tree(@args[1..]? || [] of String) if @args.first? == "tree"
        return cycle if @args.first? == "cycle"

        if @args.size < 2
          name = Tkx.program_name
          return usage("dep <id> <dependency-id>\n" \
                       "       #{name} dep tree <id>  - show dependency tree\n" \
                       "       #{name} dep cycle      - find dependency cycles")
        end

        add(@args[0], @args[1])
      end

      @[Register(usage: "undep <id> <dep-id>", summary: "Remove dependency")]
      def undep : Int32
        return usage("undep <id> <dependency-id>") if @args.size < 2

        ticket = @repository.find!(@args[0])
        dep_id = @repository.resolve_id(@args[1])

        unless ticket.remove_dep(dep_id)
          puts "Dependency not found"
          return 1
        end

        @repository.save(ticket)
        puts "Removed dependency: #{ticket.id} -/-> #{dep_id}"
        0
      end

      private def add(id_arg : String, dep_arg : String) : Int32
        ticket = @repository.find!(id_arg)
        dep_id = @repository.resolve_id(dep_arg)

        unless ticket.add_dep(dep_id)
          puts "Dependency already exists"
          return 0
        end

        @repository.save(ticket)
        puts "Added dependency: #{ticket.id} -> #{dep_id}"
        0
      end

      private def tree(args : Array(String)) : Int32
        full_mode = false
        root_query = ""

        parser = ArgParser.new(args)
        parser.switch("--full") { full_mode = true }
        parser.positional { |v| root_query = v }
        return 1 unless parser.parse!

        return usage("dep tree [--full] <id>") if root_query.empty?

        graph = @repository.dependency_graph
        root = graph.resolve(root_query)
        graph.print_tree(root, full_mode)
        0
      end

      private def cycle : Int32
        graph = @repository.dependency_graph(exclude_closed: true)
        cycles = graph.cycles

        if cycles.empty?
          puts "No dependency cycles found"
          return 0
        end

        cycles.each_with_index do |chain, idx|
          puts "" if idx > 0
          puts "Cycle #{idx + 1}: #{chain.join(" -> ")}"
          graph.normalize(chain).each do |member|
            puts "  %-8s [%s] %s" % [member, graph.status_of(member), graph.title_of(member)]
          end
        end
        0
      end
    end
  end
end
