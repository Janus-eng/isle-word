#!/usr/bin/env python3
"""给具象名词配 emoji：手工表优先，其余用 emoji 官方名精确匹配。"""
import json

import emoji

# 人工挑选的高频具象词（避免 CLDR 关键词把 car 配成电车这类错配）
MANUAL = {
    'car': '🚗', 'taxi': '🚕', 'bus': '🚌', 'train': '🚆', 'tram': '🚋',
    'subway': '🚇', 'bicycle': '🚲', 'motorcycle': '🏍️', 'airplane': '✈️',
    'ship': '🚢', 'boat': '⛵', 'rocket': '🚀', 'ambulance': '🚑',
    'truck': '🚚', 'van': '🚐', 'helicopter': '🚁', 'tractor': '🚜',
    'hospital': '🏥', 'school': '🏫', 'university': '🎓', 'library': '📚',
    'hotel': '🏨', 'restaurant': '🍽️', 'bank': '🏦', 'shop': '🏬',
    'market': '🏪', 'museum': '🏛️', 'church': '⛪', 'temple': '🛕',
    'cinema': '🎬', 'gym': '🏋️', 'factory': '🏭', 'castle': '🏰',
    'house': '🏠', 'door': '🚪', 'window': '🪟', 'bed': '🛏️',
    'chair': '🪑', 'table': '🪑', 'desk': '🖥️', 'sofa': '🛋️',
    'lamp': '💡', 'clock': '⏰', 'key': '🔑', 'lock': '🔒',
    'bread': '🍞', 'rice': '🍚', 'noodle': '🍜', 'soup': '🍲',
    'meat': '🍖', 'egg': '🥚', 'milk': '🥛', 'cheese': '🧀',
    'butter': '🧈', 'cake': '🍰', 'chocolate': '🍫', 'candy': '🍬',
    'coffee': '☕', 'tea': '🍵', 'water': '💧', 'juice': '🧃',
    'wine': '🍷', 'beer': '🍺', 'salt': '🧂', 'sugar': '🍬',
    'apple': '🍎', 'banana': '🍌', 'orange': '🍊', 'grape': '🍇',
    'lemon': '🍋', 'peach': '🍑', 'pear': '🍐', 'cherry': '🍒',
    'strawberry': '🍓', 'tomato': '🍅', 'potato': '🥔', 'carrot': '🥕',
    'onion': '🧅', 'cabbage': '🥬', 'mushroom': '🍄',
    'dog': '🐕', 'cat': '🐈', 'bird': '🐦', 'horse': '🐎',
    'cow': '🐄', 'pig': '🐖', 'sheep': '🐑', 'chicken': '🐔',
    'duck': '🦆', 'rabbit': '🐰', 'tiger': '🐯', 'lion': '🦁',
    'bear': '🐻', 'elephant': '🐘', 'monkey': '🐒', 'snake': '🐍',
    'mouse': '🐭', 'wolf': '🐺', 'fox': '🦊', 'deer': '🦌',
    'whale': '🐳', 'dolphin': '🐬', 'shark': '🦈', 'butterfly': '🦋',
    'bee': '🐝', 'spider': '🕷️', 'ant': '🐜',
    'tree': '🌳', 'flower': '🌸', 'grass': '🌿', 'leaf': '🍃',
    'rain': '🌧️', 'snow': '❄️', 'wind': '🌬️', 'cloud': '☁️',
    'sun': '☀️', 'moon': '🌙', 'star': '⭐', 'mountain': '⛰️',
    'river': '🏞️', 'lake': '🌊', 'sea': '🌊', 'ocean': '🌊',
    'beach': '🏖️', 'island': '🏝️', 'forest': '🌲', 'desert': '🏜️',
    'fire': '🔥', 'ice': '🧊', 'rainbow': '🌈',
    'doctor': '👨‍⚕️', 'nurse': '👩‍⚕️', 'teacher': '👩‍🏫',
    'student': '🧑‍🎓', 'farmer': '👨‍🌾', 'driver': '🚗',
    'soldier': '🪖', 'singer': '🎤', 'artist': '🎨', 'baby': '👶',
    'eye': '👁️', 'ear': '👂', 'nose': '👃', 'mouth': '👄',
    'tooth': '🦷', 'hand': '✋', 'foot': '🦶', 'heart': '❤️',
    'hair': '💇', 'blood': '🩸', 'bone': '🦴',
    'book': '📖', 'pen': '🖊️', 'pencil': '✏️', 'paper': '📄',
    'letter': '✉️', 'newspaper': '📰', 'magazine': '📓', 'map': '🗺️',
    'picture': '🖼️', 'photo': '📷', 'film': '🎞️', 'music': '🎵',
    'song': '🎶', 'guitar': '🎸', 'piano': '🎹', 'drum': '🥁',
    'violin': '🎻', 'phone': '📱', 'computer': '💻',
    'television': '📺', 'radio': '📻', 'camera': '📷', 'watch': '⌚',
    'bag': '👜', 'box': '📦', 'bottle': '🍾', 'cup': '🥤',
    'glass': '🥛', 'plate': '🍽️', 'spoon': '🥄', 'fork': '🍴',
    'knife': '🔪', 'bowl': '🥣', 'shirt': '👕', 'dress': '👗',
    'coat': '🧥', 'hat': '🎩', 'shoe': '👞', 'sock': '🧦',
    'glove': '🧤', 'scarf': '🧣', 'ring': '💍', 'glasses': '👓',
    'money': '💰', 'coin': '🪙', 'gift': '🎁', 'ticket': '🎫',
    'stamp': '📮', 'card': '💳', 'umbrella': '☂️', 'wallet': '👛',
    'ball': '⚽', 'game': '🎮', 'toy': '🧸', 'doll': '🪆',
    'kite': '🪁', 'dance': '💃', 'swim': '🏊', 'run': '🏃',
    'sleep': '😴', 'cry': '😢', 'laugh': '😂', 'cook': '🍳',
    'read': '📖', 'write': '✍️', 'paint': '🎨', 'sing': '🎤',
    'walk': '🚶', 'jump': '🤸',
}

NAME = {}
for ch, d in emoji.EMOJI_DATA.items():
    name = d.get('en', '').strip(':')
    if name:
        NAME.setdefault(name, ch)


def pick(word):
    if word in MANUAL:
        return MANUAL[word]
    for c in (word, word + 's'):
        if c in NAME:
            return NAME[c]
    return None


words = json.load(open('/root/workspace/isle_word/assets/data/words.json',
                       encoding='utf-8'))['words']
filled, manual_n = 0, 0
for w in words:
    k = w['word'].lower()
    e = pick(k)
    if not e:
        continue
    if w.get('emoji') and w['id'] <= 30:
        continue  # 手工词原有的 emoji 保留
    w['emoji'] = e
    filled += 1
    if k in MANUAL:
        manual_n += 1
json.dump({'version': 4, 'source': 'kajweb/dict + CLDR emoji 手工映射',
           'words': words},
          open('/root/workspace/isle_word/assets/data/words.json', 'w',
               encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
print('filled', filled, 'manual', manual_n,
      'total emoji', sum(1 for w in words if w.get('emoji')))
