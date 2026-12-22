shader_type canvas_item;

uniform vec4 hat : source_color = vec4(0.0);
uniform vec4 eye : source_color = vec4(0.0);
uniform vec4 skin : source_color = vec4(0.0);
uniform vec4 suit : source_color = vec4(0.0);
uniform vec4 shoe : source_color = vec4(0.0);

uniform vec4 hat_swap : source_color = vec4(0.0);
uniform vec4 eye_swap : source_color = vec4(0.0);
uniform vec4 skin_swap : source_color = vec4(0.0);
uniform vec4 suit_swap : source_color = vec4(0.0);
uniform vec4 shoe_swap : source_color = vec4(0.0);


void fragment(){
	vec4 col = texture(TEXTURE, UV);
	
	if (col == hat){
		col = hat_swap;
	}
	else if (col == eye){
		col = eye_swap;
	}
	else if (col == skin){
		col = skin_swap;
	}
	else if (col == suit){
		col = suit_swap;
	}
	else if (col == shoe){
		col = shoe_swap;
	}
	
	COLOR = col;
}