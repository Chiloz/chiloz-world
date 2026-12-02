from common import *
EXPOSURE = 0.0
def setup_world(sky=True, strength=1.0):
    w = bpy.data.worlds.new('W'); bpy.context.scene.world = w; w.use_nodes = True
    nt = w.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputWorld'); bg = nt.nodes.new('ShaderNodeBackground')
    if sky:
        sk = nt.nodes.new('ShaderNodeTexSky'); sk.sky_type = 'MULTIPLE_SCATTERING'; sk.sun_elevation = math.radians(12); sk.sun_rotation = math.radians(200); sk.altitude = 0
        nt.links.new(sk.outputs['Color'], bg.inputs['Color'])
    else:
        bg.inputs['Color'].default_value = (0.55, 0.65, 0.85, 1)
    bg.inputs['Strength'].default_value = strength
    nt.links.new(bg.outputs['Background'], out.inputs['Surface'])
def render(path, cam_loc, target, res=(960, 600), lens=24, samples=24, ortho=None, clip=(0.1, 1000)):
    sc = bpy.context.scene
    cam = bpy.data.objects.get('PCAM')
    if cam is None:
        cd = bpy.data.cameras.new('PCAM'); cam = bpy.data.objects.new('PCAM', cd); sc.collection.objects.link(cam)
    cd = cam.data; cd.lens = lens; cd.clip_start, cd.clip_end = clip
    if ortho: cd.type = 'ORTHO'; cd.ortho_scale = ortho
    else: cd.type = 'PERSP'
    cam.location = conv(cam_loc)
    d = Vector(conv(target)) - Vector(conv(cam_loc))
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = samples
    sc.cycles.use_denoising = True; sc.cycles.max_bounces = 4; sc.cycles.glossy_bounces = 3; sc.cycles.transparent_max_bounces = 8
    sc.render.resolution_x, sc.render.resolution_y = res; sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'; sc.render.filepath = path
    try: sc.view_settings.view_transform = 'AgX'
    except Exception: sc.view_settings.view_transform = 'Standard'
    sc.view_settings.exposure = EXPOSURE
    bpy.ops.render.render(write_still=True)
