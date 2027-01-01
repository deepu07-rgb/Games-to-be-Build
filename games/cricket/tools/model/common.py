# Shared by export_model.py and import_model.py
import os
HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, '..', '..'))
# the kind of surface. The game paints each one: skin tone, team colours and so on. One Blender material per kind
KINDS = ['skin', 'lips', 'eyes', 'iris', 'pupil', 'hair', 'shirt', 'shirt_trim', 'trousers', 'shoes', 'soles', 'cap', 'cap_trim',
         'helmet', 'grille', 'pads', 'pads_trim', 'gloves', 'gloves_trim']
COLOUR = dict(skin=(.62, .40, .27), lips=(.50, .25, .20), eyes=(.9, .88, .85), iris=(.12, .06, .03), pupil=(.01,) * 3, hair=(.02, .014, .01),
              shirt=(.03, .16, .62), shirt_trim=(.9, .35, .05), trousers=(.03, .14, .55), shoes=(.85,) * 3, soles=(.75,) * 3, cap=(.02, .10, .45),
              cap_trim=(.02, .07, .33), helmet=(.02, .10, .45), grille=(.6, .62, .66), pads=(.88, .88, .86), pads_trim=(.7,) * 3, gloves=(.88, .88, .86), gloves_trim=(.9, .35, .05))
BUILDS = ['build_strong', 'build_fast', 'build_umpire']  # the shape of the file itself is the fielder and spin bowler
FACES = [f'face_{i}' for i in range(1, 10)]  # 8 and 9 are the umpires
PARTS = {  # what each object is for, shown in the guide
    'body': ['head', 'neck', 'arms', 'hands', 'eyes', 'lashes', 'brow0', 'brow1', 'brow2', 'hair0', 'hair1', 'hair2', 'hair3', 'hair5', 'tail0', 'tail1', 'beard0', 'beard1'],
    'clothes': ['shirt', 'collar', 'trousers', 'shoes', 'cap', 'hat'],
    'cricket gear': ['helmet', 'padsBat', 'padsKeep', 'glovesBat', 'glovesKeep'],
    'far away': ['lo_head', 'lo_neck', 'lo_arms', 'lo_hands', 'lo_shirt', 'lo_trousers', 'lo_shoes', 'lo_hair']}
