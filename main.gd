extends Node2D
# Abstract ecology: all values are fictional gameplay parameters.
var rng := RandomNumberGenerator.new()
var cells: Array[Dictionary] = []
var food: Array[Vector2] = []
var target := Vector2(240,400)
var elapsed := 0.0
var spawn_clock := 0.0
var next_id := 1
var controlled := 0
var best_generation := 0
var extinct := false
var debug_touch_origin := Vector2.ZERO
var debug_touch_pending := false
var records: Array = []
var palette := [Color("ff315d"),Color("465bff"),Color("e8a92e"),Color("a13fe0")]
var bounds := Rect2(18,110,444,600)
func _ready() -> void:
	rng.randomize()
	var saved = FileAccess.open("user://lineages.json",FileAccess.READ)
	if saved:
		var data = JSON.parse_string(saved.get_as_text())
		if data is Array:
			records = data
	start_world()
func start_world() -> void:
	cells.clear()
	food.clear()
	elapsed=0
	spawn_clock=0
	next_id=1
	controlled=0
	best_generation=0
	extinct=false
	target=Vector2(240,400)
	cells.append(make_cell(target,0,0,0,1.0,1.0))
	for i in range(20):
		cells.append(make_cell(random_pos(),1+i%3,next_id,0,1.0,1.0))
		next_id+=1
	for i in range(85):
		food.append(random_pos())
func random_pos() -> Vector2:
	return Vector2(rng.randf_range(24,456),rng.randf_range(116,704))
func make_cell(p:Vector2,kind:int,id:int,gen:int,speed:float,eff:float) -> Dictionary:
	return {"p":p,"kind":kind,"id":id,"gen":gen,"speed":speed,"eff":eff,"energy":55.0,"angle":rng.randf_range(0,TAU),"phase":rng.randf_range(0,TAU)}
func _input(event:InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			if extinct:
				start_world()
			else:
				target=event.position.clamp(bounds.position,bounds.end)
				if OS.is_debug_build() and event is InputEventScreenTouch:
					for c in cells:
						if c.id==controlled:
							debug_touch_origin=c.p
							debug_touch_pending=true
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if event is InputEventScreenDrag or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			target=event.position.clamp(bounds.position,bounds.end)
func _process(delta:float) -> void:
	var dt:float=min(delta,0.05)
	if extinct:
		queue_redraw()
		return
	elapsed+=dt
	spawn_clock+=dt
	var scarcity:float=clampf((elapsed-45.0)/45.0,0,1)
	if spawn_clock>lerpf(0.18,1.4,scarcity):
		spawn_clock=0
		if food.size()<110:
			food.append(random_pos())
	var newborns:Array[Dictionary]=[]
	var dead:Array[int]=[]
	for c in cells:
		var p:Vector2=c.p
		var goal:Vector2=target if c.id==controlled else p+Vector2.from_angle(c.angle)*40
		if c.id!=controlled:
			var nearest:float=100.0
			for f in food:
				var d:float=p.distance_to(f)
				if d<nearest:
					nearest=d
					goal=f
			c.angle+=rng.randf_range(-1,1)*dt
		var dir:Vector2=p.direction_to(goal)
		if p.distance_to(goal)>5:
			c.angle=dir.angle()
			p+=dir*42.0*c.speed*dt
		p=p.clamp(bounds.position,bounds.end)
		c.p=p
		if debug_touch_pending and c.id==controlled and p.distance_to(debug_touch_origin)>8.0:
			debug_touch_pending=false
			print("PETRI_TOUCH_MOVED")
		c.energy-=dt*(1.0+0.6*c.speed+scarcity*0.5)/c.eff
		for j in range(food.size()-1,-1,-1):
			if p.distance_to(food[j])<12:
				food.remove_at(j)
				c.energy+=11.0
				break
		if c.energy>=100 and cells.size()+newborns.size()<85:
			c.energy=48.0
			var s:float=clampf(c.speed+rng.randf_range(-0.12,0.12),0.65,1.5)
			var e:float=clampf(c.eff+rng.randf_range(-0.12,0.12),0.65,1.5)
			var child=make_cell((p+Vector2.from_angle(c.angle+PI)*15).clamp(bounds.position,bounds.end),c.kind,next_id,c.gen+1,s,e)
			child.energy=48.0
			newborns.append(child)
			next_id+=1
			c.gen+=1
			if c.kind==0:
				best_generation=maxi(best_generation,child.gen)
		if c.energy<=0:
			dead.append(c.id)
			food.append(p)
	for i in range(cells.size()-1,-1,-1):
		if cells[i].id in dead:
			cells.remove_at(i)
	cells.append_array(newborns)
	var survivors:Array[Dictionary]=[]
	for c in cells:
		if c.kind==0:
			survivors.append(c)
	if survivors.is_empty():
		extinct=true
		archive_lineage()
	elif controlled in dead:
		controlled=survivors[0].id
	queue_redraw()
func archive_lineage() -> void:
	records.append({"seconds":int(elapsed),"generation":best_generation,"outcome":"extinct"})
	var file=FileAccess.open("user://lineages.json",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(records))
func _draw() -> void:
	var font=ThemeDB.fallback_font
	draw_rect(Rect2(0,0,480,800),Color("08070d"))
	draw_string(font,Vector2(24,48),"P E T R I",HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color("f4e8ef"))
	var state="GENESIS" if elapsed<20 else ("BLOOM" if elapsed<45 else ("HUNGER" if elapsed<90 else "THE DARKENING"))
	draw_string(font,Vector2(24,80),state+"   /   "+str(int(elapsed))+"s",HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("e77a9f"))
	for f in food:
		draw_circle(f,2.2,Color("d8a44d"))
	for c in cells:
		draw_cell(c)
	var count=0
	var energy=0.0
	for c in cells:
		if c.kind==0:
			count+=1
		if c.id==controlled:
			energy=c.energy
	draw_string(font,Vector2(24,748),"LINEAGE  /  "+str(count)+" living   •   G"+str(best_generation),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("f2d5e1"))
	draw_rect(Rect2(24,763,150,3),Color("392132"))
	draw_rect(Rect2(24,763,150*clampf(energy/100,0,1),3),palette[0])
	if extinct:
		draw_rect(Rect2(0,0,480,800),Color(0.02,0.01,0.04,0.83))
		draw_string(font,Vector2(75,350),"Your lineage has ended.",HORIZONTAL_ALIGNMENT_LEFT,-1,25,Color("ff759d"))
		draw_string(font,Vector2(75,390),"Preserved in the archive: "+str(records.size()),HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
		draw_string(font,Vector2(75,435),"Touch to begin again.",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
func draw_cell(c:Dictionary) -> void:
	var col:Color=palette[c.kind]
	var p:Vector2=c.p
	var length:float=12.0*c.speed
	var radius:float=5.0*c.eff
	draw_set_transform(p,c.angle)
	for j in range(4,0,-1):
		draw_line(Vector2(-length,0),Vector2(length,0),Color(col.r,col.g,col.b,0.035),radius*2+j*5,true)
	draw_line(Vector2(-length,0),Vector2(length,0),Color(col.r,col.g,col.b,0.35),radius*2,true)
	draw_arc(Vector2(-length,0),radius,PI/2,PI*1.5,14,col,1.4,true)
	draw_arc(Vector2(length,0),radius,-PI/2,PI/2,14,col,1.4,true)
	draw_line(Vector2(-length,-radius),Vector2(length,-radius),col,1.4,true)
	draw_line(Vector2(-length,radius),Vector2(length,radius),col,1.4,true)
	for j in range(14):
		var x:float=sin(j*12.989+c.phase)*length
		var y:float=cos(j*7.53+c.phase)*radius*0.75
		draw_circle(Vector2(x,y),0.8,Color(col.r,col.g,col.b,0.8))
	var points=PackedVector2Array()
	for j in range(18):
		points.append(Vector2(-length-radius-j*1.6,sin(j*0.5-elapsed*8+c.phase)*j*0.22))
	draw_polyline(points,col,1.1,true)
	if c.id==controlled:
		draw_arc(Vector2.ZERO,22,0,TAU,40,Color(1,1,1,0.35),0.8,true)
	draw_set_transform(Vector2.ZERO)
