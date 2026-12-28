# OpenGL compatibility renderer using the system GL and X11 libraries.
require 'fiddle/import'
module RQGL
  extend Fiddle::Importer
  dlload 'libGL.so.1'
  extern 'void glClearColor(float,float,float,float)'
  extern 'void glClear(unsigned int)'
  extern 'void glEnable(unsigned int)'
  extern 'void glViewport(int,int,int,int)'
  extern 'void glMatrixMode(unsigned int)'
  extern 'void glLoadIdentity()'
  extern 'void glFrustum(double,double,double,double,double,double)'
  extern 'void glRotatef(float,float,float,float)'
  extern 'void glTranslatef(float,float,float)'
  extern 'void glBegin(unsigned int)'
  extern 'void glEnd()'
  extern 'void glColor3f(float,float,float)'
  extern 'void glVertex3f(float,float,float)'
  extern 'unsigned int glGenLists(int)'
  extern 'void glNewList(unsigned int,unsigned int)'
  extern 'void glEndList()'
  extern 'void glCallList(unsigned int)'
  extern 'void glDeleteLists(unsigned int,int)'
end

class GLTerrain
  FACES = [
    [[-1,0,0],[[0,0,0],[0,0,1],[0,1,1],[0,1,0]],0.72],
    [[1,0,0],[[1,0,1],[1,0,0],[1,1,0],[1,1,1]],0.82],
    [[0,-1,0],[[0,0,1],[0,0,0],[1,0,0],[1,0,1]],0.48],
    [[0,1,0],[[0,1,0],[0,1,1],[1,1,1],[1,1,0]],1.0],
    [[0,0,-1],[[1,0,0],[0,0,0],[0,1,0],[1,1,0]],0.68],
    [[0,0,1],[[0,0,1],[1,0,1],[1,1,1],[0,1,1]],0.9]
  ].freeze
  def initialize
    @lists = {}
    @snapshot = nil
  end
  def invalidate(game)
    changes = game.state[8]
    if @snapshot.nil? || @seed != game.seed
      @lists.each_value { |id| RQGL.glDeleteLists(id,1) }
      @lists.clear
    else
      (changes.keys | @snapshot.keys).each do |key|
        next if changes[key] == @snapshot[key]
        n = key.to_i
        x,z = n%64,(n/64)%64
        [[x,z],[x-1,z],[x+1,z],[x,z-1],[x,z+1]].each do |a,b|
          id = @lists.delete([a/16,b/16])
          RQGL.glDeleteLists(id,1) if id
        end
      end
    end
    @snapshot = changes.dup
    @seed = game.seed
  end
  def compile(game,cx,cz)
    id = RQGL.glGenLists(1)
    raise 'OpenGL display list allocation failed' if id.zero?
    RQGL.glNewList(id,0x1300)
    RQGL.glBegin(7)
    (cx*16...cx*16+16).each do |x|
      (cz*16...cz*16+16).each do |z|
        32.times do |y|
          material = game.cell(x,y,z)
          next if material.zero?
          rgb = RedQuest::COLORS[material]
          FACES.each do |(dx,dy,dz),vertices,shade|
            next unless game.cell(x+dx,y+dy,z+dz).zero?
            variation = 0.92 + ((x*17+y*13+z*7)%9)*0.01
            RQGL.glColor3f(*rgb.map { |c| c/255.0*shade*variation })
            vertices.each { |a,b,c| RQGL.glVertex3f(x+a,y+b,z+c) }
          end
        end
      end
    end
    RQGL.glEnd
    RQGL.glEndList
    id
  end
  def draw(game)
    invalidate(game)
    4.times do |cx|
      4.times do |cz|
        RQGL.glCallList(@lists[[cx,cz]] ||= compile(game,cx,cz))
      end
    end
  end
end
