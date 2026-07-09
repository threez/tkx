require "./ticket"
require "./errors"

module Tkx
  # In-memory id/status/title/deps view over a set of tickets, built by
  # Repository#dependency_graph. Used by `dep tree` and `dep cycle` --
  # folds what used to be dep.cr's throwaway Graph/TreeCalculator classes
  # into one reusable, library-usable type.
  class DependencyGraph
    getter statuses = {} of String => String
    getter titles = {} of String => String
    getter deps = {} of String => Array(String)

    def initialize(tickets : Array(Ticket))
      tickets.each do |ticket|
        statuses[ticket.id] = ticket.status
        titles[ticket.id] = ticket.title
        deps[ticket.id] = ticket.deps
      end
    end

    # Exact id match wins outright; otherwise falls back to a substring
    # match against every known id in this graph.
    def resolve(raw_query : String) : String
      query = raw_query.strip
      return query if statuses.has_key?(query)

      matches = statuses.keys.select(&.includes?(query))
      case matches.size
      when 0 then raise TicketNotFound.new(query)
      when 1 then matches.first
      else        raise AmbiguousTicketId.new(query)
      end
    end

    def status_of(id : String) : String?
      statuses[id]?
    end

    def title_of(id : String) : String?
      titles[id]?
    end

    def deps_of(id : String) : Array(String)
      deps[id]? || [] of String
    end

    def cycles : Array(Array(String))
      state = {} of String => Int32
      result = [] of Array(String)
      seen = Set(String).new

      statuses.keys.sort!.each do |id|
        next unless (state[id]? || 0) == 0
        if chain = find_cycle(id, state)
          key = normalize(chain).join(",")
          unless seen.includes?(key)
            seen << key
            result << chain
          end
        end
      end
      result
    end

    # Rotates a cycle (dropping the closing duplicate) to start at its
    # lexicographically smallest member, so equivalent cycles discovered
    # from different starting points dedupe to the same key.
    def normalize(chain : Array(String)) : Array(String)
      members = chain[0..-2]
      min_idx = 0
      members.each_with_index { |member, i| min_idx = i if member < members[min_idx] }
      (0...members.size).map { |i| members[(min_idx + i) % members.size] }
    end

    # For every node reachable from `root` (over cycle-free paths), the
    # maximum depth at which it's reached.
    def max_depth_from(root : String) : Hash(String, Int32)
      max_depth = {} of String => Int32
      visit_max_depth(root, 0, [] of String, max_depth)
      max_depth
    end

    def print_tree(root : String, full_mode : Bool, io : IO = STDOUT) : Nil
      max_depth = max_depth_from(root)
      subtree_memo = {} of String => Int32
      io.puts line_for(root)
      printed = Set{root}
      print_children(root, 0, "", ":#{root}:", printed, full_mode, max_depth, subtree_memo, io)
    end

    private def find_cycle(node : String, state : Hash(String, Int32), path : Array(String) = [] of String) : Array(String)?
      return nil unless statuses.has_key?(node)
      return nil if (state[node]? || 0) == 2

      if (state[node]? || 0) == 1
        idx = path.index(node)
        return nil unless idx
        return path[idx..] + [node]
      end

      state[node] = 1
      new_path = path + [node]
      (deps[node]? || [] of String).each do |child|
        result = find_cycle(child, state, new_path)
        return result if result
      end
      state[node] = 2
      nil
    end

    private def visit_max_depth(id : String, depth : Int32, path : Array(String), max_depth : Hash(String, Int32)) : Nil
      return unless statuses.has_key?(id)
      return if path.includes?(id)

      current = max_depth[id]?
      max_depth[id] = depth if current.nil? || depth > current

      new_path = path + [id]
      (deps[id]? || [] of String).each do |child|
        next if child.empty?
        visit_max_depth(child, depth + 1, new_path, max_depth)
      end
    end

    private def subtree_depth(id : String, max_depth : Hash(String, Int32), memo : Hash(String, Int32), path : Array(String) = [] of String) : Int32
      if cached = memo[id]?
        return cached
      end
      return max_depth[id]? || 0 if path.includes?(id)

      new_path = path + [id]
      max_sub = max_depth[id]? || 0
      (deps[id]? || [] of String).each do |child|
        next if child.empty? || !statuses.has_key?(child)
        d = subtree_depth(child, max_depth, memo, new_path)
        max_sub = d if d > max_sub
      end
      memo[id] = max_sub
      max_sub
    end

    private def line_for(id : String) : String
      "#{id} [#{statuses[id]?}] #{titles[id]?}"
    end

    private def print_children(id : String, depth : Int32, prefix : String, path : String, printed : Set(String), full_mode : Bool, max_depth : Hash(String, Int32), memo : Hash(String, Int32), io : IO) : Nil
      candidates = (deps[id]? || [] of String).select { |child| eligible_child?(child, depth, path, printed, full_mode, max_depth) }
      return if candidates.empty?

      sorted = candidates.sort do |left, right|
        left_depth = subtree_depth(left, max_depth, memo)
        right_depth = subtree_depth(right, max_depth, memo)
        left_depth != right_depth ? left_depth <=> right_depth : left <=> right
      end

      sorted.each_with_index do |child, i|
        is_last = i == sorted.size - 1
        connector = is_last ? "└── " : "├── "
        io.puts "#{prefix}#{connector}#{line_for(child)}"
        printed << child unless full_mode
        new_prefix = prefix + (is_last ? "    " : "│   ")
        print_children(child, depth + 1, new_prefix, path + child + ":", printed, full_mode, max_depth, memo, io)
      end
    end

    # A dep is worth descending into only if it's a real, known ticket not
    # already accounted for elsewhere in this tree: not blank, present in
    # this graph, not already printed (unless --full), reached at its true
    # max depth (unless --full, which shows every occurrence), and not
    # already on the current path (which would be a cycle).
    private def eligible_child?(child : String, depth : Int32, path : String, printed : Set(String), full_mode : Bool, max_depth : Hash(String, Int32)) : Bool
      return false if child.empty?
      return false unless statuses.has_key?(child)
      return false if !full_mode && printed.includes?(child)
      return false unless max_depth.has_key?(child)
      return false if !full_mode && depth + 1 != max_depth[child]
      return false if path.includes?(":#{child}:")
      true
    end
  end
end
