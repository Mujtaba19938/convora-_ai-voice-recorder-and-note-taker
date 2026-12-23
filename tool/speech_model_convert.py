"""Puts a fine-tuned Whisper's weights into the layout of whisper.cpp's file.

    python3 tool/speech_model_convert.py ggml-large-v3-turbo.bin \
        model.safetensors out-f16.bin

Everything but the weights (sizes, sound filters, vocabulary) is copied from
the official file of the same model. Needs numpy and safetensors, no torch.
"""

import re
import struct
import sys

import numpy as np
from safetensors import safe_open

LAYER = {
    "attn.key": "self_attn.k_proj",
    "attn.query": "self_attn.q_proj",
    "attn.value": "self_attn.v_proj",
    "attn.out": "self_attn.out_proj",
    "attn_ln": "self_attn_layer_norm",
    "cross_attn.key": "encoder_attn.k_proj",
    "cross_attn.query": "encoder_attn.q_proj",
    "cross_attn.value": "encoder_attn.v_proj",
    "cross_attn.out": "encoder_attn.out_proj",
    "cross_attn_ln": "encoder_attn_layer_norm",
    "mlp.0": "fc1",
    "mlp.2": "fc2",
    "mlp_ln": "final_layer_norm",
}
OTHER = {
    "encoder.positional_embedding": "encoder.embed_positions.weight",
    "decoder.positional_embedding": "decoder.embed_positions.weight",
    "decoder.token_embedding.weight": "decoder.embed_tokens.weight",
    "encoder.ln_post.weight": "encoder.layer_norm.weight",
    "encoder.ln_post.bias": "encoder.layer_norm.bias",
    "decoder.ln.weight": "decoder.layer_norm.weight",
    "decoder.ln.bias": "decoder.layer_norm.bias",
}


def hugging_face_name(name):
    m = re.match(r"(encoder|decoder)\.blocks\.(\d+)\.(.+)\.(weight|bias)$", name)
    if m:
        name = f"{m[1]}.layers.{m[2]}.{LAYER[m[3]]}.{m[4]}"
    return "model." + OTHER.get(name, name)


def main(official, weights, out):
    with open(official, "rb") as src, open(out, "wb") as dst:
        ints = lambda n: struct.unpack("i" * n, src.read(4 * n))
        src.read(48)
        rows, columns = ints(2)
        src.seek(4 * rows * columns, 1)
        for _ in range(ints(1)[0]):
            src.seek(ints(1)[0], 1)
        end = src.tell()
        src.seek(0)
        dst.write(src.read(end))

        used = set()
        with safe_open(weights, "np") as tuned:
            while head := src.read(12):
                count, length, kind = struct.unpack("3i", head)
                sizes = src.read(4 * count)
                name = src.read(length)
                shape = struct.unpack("i" * count, sizes)[::-1]
                dtype = [np.float32, np.float16][kind]
                src.seek(int(np.prod(shape)) * dtype().nbytes, 1)
                key = hugging_face_name(name.decode())
                used.add(key)
                data = tuned.get_tensor(key)
                assert [n for n in data.shape if n > 1] == [
                    n for n in shape if n > 1
                ], (key, data.shape, shape)
                data = data.astype(np.float16).astype(dtype)
                dst.write(head + sizes + name + data.tobytes())
            left = set(tuned.keys()) - used
            assert not left, f"not written: {left}"


if __name__ == "__main__":
    main(*sys.argv[1:4])
