# player.glb -> ../assets/player.json, a text form that every host serves inline
import base64, json, os
H = os.path.dirname(os.path.abspath(__file__))
json.dump({'glb': base64.b64encode(open(os.path.join(H, 'player.glb'), 'rb').read()).decode()}, open(os.path.join(H, '..', 'assets', 'player.json'), 'w'))
