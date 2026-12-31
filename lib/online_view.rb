# Shared read-only online presentation for MRI and mruby.
# No network or file APIs: hosts transport authoritative snapshots.
class QuestSession
  def online_rows(raw)
    raw.split("\n",-1).map { |line| line.empty? ? [] : line.split(',').map { |s| s.to_f } }
  end
  def online_apply(state,terrain,edits,status)
    rows=online_rows(state)
    raise 'Invalid online snapshot' unless rows.size==7 && rows[0].size==3 && rows[1].size==2 && rows[2].size==6 && rows[3].size==5
    @game.online_snapshot(rows,terrain,edits)
    if !terrain.empty?
      @dirty=(0...16).to_a
      @camera=@game.pos.map(&:to_f)
    end
    @online_status=status
  end
  def online_camera(dt)
    3.times do |i|
      p=@game.pos[i]
      @camera[i]=(p-@camera[i]).abs>4 ? p.to_f : @camera[i]+(p-@camera[i])*[dt.to_f.clamp(0,0.1)*14,1.0].min
    end
  end
  alias offline_status status
  def status
    @online_status || offline_status
  end
end

class RedQuest
  def online_triplets(row)
    QuestSession.groups(row.map(&:to_i),3)
  end
  def online_snapshot(rows,terrain,edits)
    unless terrain.empty?
      raise 'Invalid terrain size' unless terrain.bytesize==64*64*32
      cells=terrain.bytes.map { |b| b-48 }
      raise 'Invalid material' unless cells.all? { |b| b.between?(0,6) }
      @cells=cells
      @changes={}
    end
    unless edits.empty?
      numbers=edits.split(',').map(&:to_i)
      raise 'Invalid edits' unless numbers.size%2==0
      QuestSession.groups(numbers,2).each do |i,id|
        raise 'Invalid block' unless i.between?(4096,131071) && id.between?(0,5)
        edit([i%64,i/4096,(i/64)%64],id)
      end
    end
    @pos=rows[0].map(&:to_i)
    @yaw,@pitch=rows[1]
    @bag=rows[2].map(&:to_i)
    @selected,@life,@food,@turn,@shells=rows[3].map(&:to_i)
    @lights=online_triplets(rows[4]);@mobs=online_triplets(rows[5]);@visitors=online_triplets(rows[6])
  end
end
