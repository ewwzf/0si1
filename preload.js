'use strict';

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('installerStudio', {
  getDefaults: () => ipcRenderer.invoke('defaults:get'),
  pickImage: (kind) => ipcRenderer.invoke('dialog:image', kind),
  pickIcon: () => ipcRenderer.invoke('dialog:icon'),
  pickFile: (options) => ipcRenderer.invoke('dialog:file', options),
  pickFolder: (options) => ipcRenderer.invoke('dialog:folder', options),
  readImage: (file) => ipcRenderer.invoke('fs:image', file),
  dirStats: (dir) => ipcRenderer.invoke('fs:stats', dir),
  saveProject: (project, suggested) => ipcRenderer.invoke('project:save', project, suggested),
  openProject: () => ipcRenderer.invoke('project:open'),
  build: (project, options) => ipcRenderer.invoke('build:run', project, options),
  onBuildLog: (callback) => {
    ipcRenderer.on('build:log', (event, line) => callback(line));
  },
  showItem: (target) => ipcRenderer.invoke('shell:showItem', target),
  openPath: (target) => ipcRenderer.invoke('shell:openPath', target),
  windowControl: (action) => ipcRenderer.invoke('window:control', action)
});
