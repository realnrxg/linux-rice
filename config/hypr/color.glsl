#version 300 es
precision mediump float;

in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec4 pixColor = texture(tex, v_texcoord);
    vec3 rgb = pixColor.rgb;

    float brightness = 0.04;
    float contrast   = 1.04;
    float gamma      = 1.00;

    rgb = pow(max(rgb, vec3(0.0)), vec3(1.0 / gamma));

    rgb = (rgb - 0.5) * contrast + 0.5;

    rgb = rgb + brightness;

    fragColor = vec4(clamp(rgb, 0.0, 1.0), pixColor.a);
}
