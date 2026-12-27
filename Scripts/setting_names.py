"""The one table translating the app's setting names into the engine's.

Both bridges import it. It is found because Python puts a script's own folder
on the import path, so build_app.sh has to ship it beside them.
"""
from __future__ import annotations

# Swift sends camelCase; the engine's schema is snake_case. Only the spelling is
# translated here -- validation and defaults belong to services.settings_schema,
# so a field the app does not know about cannot break loading.
FIELD_ALIASES = {
    "ollamaURL": "ollama_url",
    "ollamaModel": "ollama_model",
    "llamacppURL": "llamacpp_url",
    "llamacppModel": "llamacpp_model",
    "localModelRoot": "local_model_root",
    "localModelName": "local_model_name",
    "modelsRoot": "models_root",
    "semanticNaming": "semantic_naming",
    "defaultFormats": "default_formats",
    "outputWidth": "output_width",
    "outputHeight": "output_height",
    "canvasMode": "canvas_mode",
    "bitmapExportMode": "bitmap_export_mode",
    "minArea": "min_area",
    "mergeGap": "merge_gap",
    "svgSplit": "svg_split",
    "psdLayers": "psd_layers",
    "psdLayout": "psd_layout",
    "lastInputPath": "last_input_path",
    "lastOutputDir": "last_output_dir",
}

# App-only settings the engine has no opinion about.
APP_ONLY_KEYS = {"backendRoot", "backendRootChosen", "pythonPath"}


def engine_settings(raw: dict) -> dict:
    """The app's payload under the engine's names, without the app-only keys."""
    return {
        FIELD_ALIASES.get(key, key): value
        for key, value in raw.items()
        if key not in APP_ONLY_KEYS
    }
