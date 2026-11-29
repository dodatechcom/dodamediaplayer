import os
import random

from PyQt6.QtCore import QObject, pyqtSlot, pyqtSignal, pyqtProperty


class Playlist(QObject):
    itemsChanged = pyqtSignal()
    currentIndexChanged = pyqtSignal(int)

    ITEM_ALL = 2
    ITEM_ONE = 1
    ITEM_NONE = 0

    def __init__(self, parent=None):
        super().__init__(parent)
        self._items = []
        self._current = -1
        self._shuffle = False
        self._repeat = 0
        self._history = []

    @pyqtProperty("QVariantList", notify=itemsChanged)
    def items(self):
        return list(self._items)

    @pyqtProperty(int, notify=currentIndexChanged)
    def currentIndex(self):
        return self._current

    @currentIndex.setter
    def currentIndex(self, val):
        self.setCurrentIndex(int(val) if isinstance(val, (int, float)) else -1)

    @pyqtSlot(int)
    def setCurrentIndex(self, idx: int):
        if idx < 0 or idx >= len(self._items):
            idx = -1
        if self._current != idx:
            self._current = idx
            self.currentIndexChanged.emit(self._current)

    @pyqtProperty(bool, notify=itemsChanged)
    def shuffle(self):
        return self._shuffle

    @shuffle.setter
    def shuffle(self, val):
        self._shuffle = bool(val)
        self._history.clear()
        self.itemsChanged.emit()

    @pyqtProperty(int, notify=itemsChanged)
    def repeatMode(self):
        return self._repeat

    @repeatMode.setter
    def repeatMode(self, val):
        self._repeat = int(val) if val in (0, 1, 2) else 0
        self.itemsChanged.emit()

    @pyqtSlot(str)
    def add(self, path):
        self._items.append(path)
        if self._current < 0:
            self._current = 0
            self.currentIndexChanged.emit(self._current)
        self.itemsChanged.emit()

    @pyqtSlot(int)
    def remove(self, index):
        if 0 <= index < len(self._items):
            self._items.pop(index)
            if self._current >= len(self._items):
                self._current = len(self._items) - 1
            elif index < self._current:
                self._current -= 1
            self.currentIndexChanged.emit(self._current)
            self.itemsChanged.emit()

    @pyqtSlot(int, int)
    def moveItem(self, fromIdx, toIdx):
        if 0 <= fromIdx < len(self._items) and 0 <= toIdx < len(self._items):
            item = self._items.pop(fromIdx)
            self._items.insert(toIdx, item)
            if self._current == fromIdx:
                self._current = toIdx
            elif fromIdx < self._current <= toIdx:
                self._current -= 1
            elif toIdx <= self._current < fromIdx:
                self._current += 1
            self.currentIndexChanged.emit(self._current)
            self.itemsChanged.emit()

    @pyqtSlot()
    def clear(self):
        self._items.clear()
        self._current = -1
        self._history.clear()
        self.currentIndexChanged.emit(-1)
        self.itemsChanged.emit()

    @pyqtSlot(result=int)
    def nextIndex(self):
        n = len(self._items)
        if n == 0:
            return -1
        if self._repeat == 1:
            return self._current
        if self._shuffle:
            # If repeat is off and we have visited all items, end playback
            unvisited = [i for i in range(n) if i != self._current and i not in self._history]
            if not unvisited and self._repeat == 0:
                return -1
            candidates = unvisited if unvisited else [i for i in range(n) if i != self._current]
            if candidates:
                idx = random.choice(candidates)
                if self._current >= 0:
                    self._history.append(self._current)
                return idx
            return self._current
        idx = self._current + 1
        if idx >= n:
            if self._repeat == 2:
                return 0
            return -1
        return idx

    @pyqtSlot(result=int)
    def peekNextIndex(self):
        n = len(self._items)
        if n == 0:
            return -1
        if self._repeat == 1:
            return self._current
        if self._shuffle:
            unvisited = [i for i in range(n) if i != self._current and i not in self._history]
            if not unvisited and self._repeat == 0:
                return -1
            candidates = unvisited if unvisited else [i for i in range(n) if i != self._current]
            return candidates[0] if candidates else self._current
        idx = self._current + 1
        if idx >= n:
            if self._repeat == 2:
                return 0
            return -1
        return idx

    @pyqtSlot(result=int)
    def previousIndex(self):
        n = len(self._items)
        if n == 0:
            return -1
        if self._repeat == 1:
            return self._current
        if self._shuffle and self._history:
            prev = self._history.pop()
            if 0 <= prev < n:
                return prev
        idx = self._current - 1
        if idx < 0:
            if self._repeat == 2:
                return n - 1
            return 0
        return idx

    @pyqtSlot(result=str)
    def currentPath(self):
        if 0 <= self._current < len(self._items):
            return self._items[self._current]
        return ""

    def save_m3u(self, filepath):
        try:
            os.makedirs(os.path.dirname(os.path.abspath(filepath)), exist_ok=True)
            with open(filepath, "w", encoding="utf-8") as f:
                f.write("#EXTM3U\n")
                for path in self._items:
                    f.write(path + "\n")
        except OSError:
            pass

    def load_m3u(self, filepath):
        items = []
        base_dir = os.path.dirname(os.path.abspath(filepath))
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                lines = f.readlines()
        except UnicodeDecodeError:
            try:
                with open(filepath, "r", encoding="latin-1") as f:
                    lines = f.readlines()
            except OSError:
                return
        except OSError:
            return

        for line in lines:
            line = line.strip()
            if line and not line.startswith("#"):
                if line.startswith(("http://", "https://", "rtmp://", "rtsp://")):
                    items.append(line)
                elif os.path.isabs(line):
                    if os.path.exists(line):
                        items.append(line)
                else:
                    rel_path = os.path.normpath(os.path.join(base_dir, line))
                    if os.path.exists(rel_path):
                        items.append(rel_path)
                    elif os.path.exists(line):
                        items.append(line)

        self._items = items
        self._current = 0 if items else -1
        self._history.clear()
        self.currentIndexChanged.emit(self._current)
        self.itemsChanged.emit()

    def set_items(self, items):
        self._items = list(items)
        self._current = 0 if items else -1
        self._history.clear()
        self.currentIndexChanged.emit(self._current)
        self.itemsChanged.emit()
