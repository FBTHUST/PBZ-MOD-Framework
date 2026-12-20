-- FP51: optional first-person visual feedback. No gameplay or time writes.
return function(a,valid,same,visible,socket,name,clamp,log)
 local B={}
 -- Exact local attack classes, reduced from the installed cooked route index.
 local routes={}
 for path in ([=[ahuablade/v2/ga_hun_guitoublade_a.ga_hun_guitoublade_a_c
ahuablade/v2/ga_hun_guitoublade_a_dash.ga_hun_guitoublade_a_dash_c
ahuablade/v2/ga_hun_guitoublade_a_dashdraw.ga_hun_guitoublade_a_dashdraw_c
ahuablade/v2/ga_hun_guitoublade_a_draw.ga_hun_guitoublade_a_draw_c
ahuablade/v2/ga_hun_guitoublade_a_snap.ga_hun_guitoublade_a_snap_c
ahuablade/v2/ga_hun_guitoublade_aa.ga_hun_guitoublade_aa_c
ahuablade/v2/ga_hun_guitoublade_aaa.ga_hun_guitoublade_aaa_c
ahuablade/v2/ga_hun_guitoublade_aaaa.ga_hun_guitoublade_aaaa_c
ahuablade/v2/ga_hun_guitoublade_aaab.ga_hun_guitoublade_aaab_c
ahuablade/v2/ga_hun_guitoublade_aaabb.ga_hun_guitoublade_aaabb_c
ahuablade/v2/ga_hun_guitoublade_aab.ga_hun_guitoublade_aab_c
ahuablade/v2/ga_hun_guitoublade_aabb.ga_hun_guitoublade_aabb_c
ahuablade/v2/ga_hun_guitoublade_ab.ga_hun_guitoublade_ab_c
ahuablade/v2/ga_hun_guitoublade_abb.ga_hun_guitoublade_abb_c
baishanfengleijian/dash/ga_hun_fengleijian_a_dash.ga_hun_fengleijian_a_dash_c
baishanfengleijian/dash/ga_hun_fengleijian_a_snap.ga_hun_fengleijian_a_snap_c
baishanfengleijian/default/ga_hun_fengleijian_a.ga_hun_fengleijian_a_c
baishanfengleijian/default/ga_hun_fengleijian_aaabb.ga_hun_fengleijian_aaabb_c
baishanfengleijian/default/ga_hun_fengleijian_aabab.ga_hun_fengleijian_aabab_c
baishanfengleijian/default/ga_hun_fengleijian_aabb.ga_hun_fengleijian_aabb_c
baishanfengleijian/draw/ga_hun_fengleijian_a_dashdraw.ga_hun_fengleijian_a_dashdraw_c
baishanfengleijian/draw/ga_hun_fengleijian_a_draw.ga_hun_fengleijian_a_draw_c
baiying/default/ga_hun_baiying_a.ga_hun_baiying_a_c
baiying/default/ga_hun_baiying_aa.ga_hun_baiying_aa_c
baiying/default/ga_hun_baiying_aaa.ga_hun_baiying_aaa_c
baiying/default/ga_hun_baiying_aaaa.ga_hun_baiying_aaaa_c
baiying/default/ga_hun_baiying_aaaaa.ga_hun_baiying_aaaaa_c
bronzesword/ga_hun_bronzesword_a.ga_hun_bronzesword_a_c
bronzesword/ga_hun_bronzesword_a_dash.ga_hun_bronzesword_a_dash_c
bronzesword/ga_hun_bronzesword_a_draw.ga_hun_bronzesword_a_draw_c
bronzesword/ga_hun_bronzesword_a_snap.ga_hun_bronzesword_a_snap_c
bronzesword/ga_hun_bronzesword_aaa.ga_hun_bronzesword_aaa_c
bronzesword/ga_hun_bronzesword_aaab.ga_hun_bronzesword_aaab_c
bronzesword/ga_hun_bronzesword_aaabb.ga_hun_bronzesword_aaabb_c
bronzesword/ga_hun_bronzesword_aabb.ga_hun_bronzesword_aabb_c
bronzesword/ga_hun_bronzesword_ab.ga_hun_bronzesword_ab_c
bronzesword/ga_hun_bronzesword_abb.ga_hun_bronzesword_abb_c
chaosblade/fire/ga_hun_chaos_aaab_fire.ga_hun_chaos_aaab_fire_c
chaosblade/fire/ga_hun_chaos_aaabb_fire.ga_hun_chaos_aaabb_fire_c
chaosblade/fire/ga_hun_chaos_aab_fire.ga_hun_chaos_aab_fire_c
chaosblade/fire/ga_hun_chaos_aabb_fire.ga_hun_chaos_aabb_fire_c
chaosblade/fire/ga_hun_chaos_ab_fire.ga_hun_chaos_ab_fire_c
chaosblade/ga_hun_chaos_a.ga_hun_chaos_a_c
chaosblade/ga_hun_chaos_a_dash.ga_hun_chaos_a_dash_c
chaosblade/ga_hun_chaos_a_dashdraw.ga_hun_chaos_a_dashdraw_c
chaosblade/ga_hun_chaos_a_draw.ga_hun_chaos_a_draw_c
chaosblade/ga_hun_chaos_aa.ga_hun_chaos_aa_c
chaosblade/ga_hun_chaos_aaa.ga_hun_chaos_aaa_c
chaosblade/ga_hun_chaos_aaaaa.ga_hun_chaos_aaaaa_c
chaosblade/ice/ga_hun_chaos_aaab_ice.ga_hun_chaos_aaab_ice_c
chaosblade/ice/ga_hun_chaos_aabb_ice.ga_hun_chaos_aabb_ice_c
chaosblade/ice/ga_hun_chaos_ab_ice.ga_hun_chaos_ab_ice_c
chaosblade/physics/ga_hun_chaos_aaab_physics.ga_hun_chaos_aaab_physics_c
chaosblade/physics/ga_hun_chaos_aaabb_physics.ga_hun_chaos_aaabb_physics_c
chaosblade/physics/ga_hun_chaos_aab_physics.ga_hun_chaos_aab_physics_c
chaosblade/physics/ga_hun_chaos_aabb_physics.ga_hun_chaos_aabb_physics_c
chaosblade/physics/ga_hun_chaos_ab_physics.ga_hun_chaos_ab_physics_c
chizhecanjian/use/drunk/ga_hun_chizhecanjian_drunk_a.ga_hun_chizhecanjian_drunk_a_c
chizhecanjian/use/drunk/ga_hun_chizhecanjian_drunk_aa.ga_hun_chizhecanjian_drunk_aa_c
chizhecanjian/use/drunk/ga_hun_chizhecanjian_drunk_aaa.ga_hun_chizhecanjian_drunk_aaa_c
chizhecanjian/use/drunk/ga_hun_chizhecanjian_drunk_aaaa.ga_hun_chizhecanjian_drunk_aaaa_c
chizhecanjian/use/drunk/ga_hun_chizhecanjian_drunk_aaaaa.ga_hun_chizhecanjian_drunk_aaaaa_c
chizhecanjian/use/normal/ga_hun_chizhecanjian_normal_a.ga_hun_chizhecanjian_normal_a_c
chizhecanjian/use/normal/ga_hun_chizhecanjian_normal_aa.ga_hun_chizhecanjian_normal_aa_c
chizhecanjian/use/normal/ga_hun_chizhecanjian_normal_aaa.ga_hun_chizhecanjian_normal_aaa_c
chizhecanjian/use/normal/ga_hun_chizhecanjian_normal_aaaa.ga_hun_chizhecanjian_normal_aaaa_c
chizhecanjian/use/normal/ga_hun_chizhecanjian_normal_aaaaa.ga_hun_chizhecanjian_normal_aaaaa_c
doublebalde/air/ga_hun_double_air_a.ga_hun_double_air_a_c
doublebalde/air/ga_hun_double_air_a_draw.ga_hun_double_air_a_draw_c
doublebalde/default/air/ga_hun_air_double_aa.ga_hun_air_double_aa_c
doublebalde/default/ga_hun_double_a.ga_hun_double_a_c
doublebalde/default/ga_hun_double_a_dash_short.ga_hun_double_a_dash_short_c
doublebalde/default/ga_hun_double_a_dashdraw_short.ga_hun_double_a_dashdraw_short_c
doublebalde/default/ga_hun_double_a_draw.ga_hun_double_a_draw_c
doublebalde/default/ga_hun_double_a_snap.ga_hun_double_a_snap_c
doublebalde/default/ga_hun_double_aa.ga_hun_double_aa_c
doublebalde/default/ga_hun_double_aaa.ga_hun_double_aaa_c
doublebalde/default/ga_hun_double_aaaa.ga_hun_double_aaaa_c
doublebalde/default/ga_hun_double_aaaaa.ga_hun_double_aaaaa_c
doublebalde/default/ga_hun_double_aaaaaa.ga_hun_double_aaaaaa_c
doublebalde/default/ga_hun_double_aaab.ga_hun_double_aaab_c
doublebalde/default/ga_hun_double_aaabb.ga_hun_double_aaabb_c
doublebalde/default/ga_hun_double_aaabbb.ga_hun_double_aaabbb_c
doublebalde/default/ga_hun_double_aab.ga_hun_double_aab_c
doublebalde/default/ga_hun_double_aabb.ga_hun_double_aabb_c
doublebalde/default/ga_hun_double_ab.ga_hun_double_ab_c
doublebalde/default/ga_hun_double_abb.ga_hun_double_abb_c
doublebalde/default/jueying/ga_hun_double_aaabb.ga_hun_double_aaabb_c
doublebalde/default/jueying/ga_hun_double_aabb.ga_hun_double_aabb_c
doublebalde/default/jueying/ga_hun_double_abb.ga_hun_double_abb_c
dualhook/default/ga_hun_dualhook_a_dashdraw.ga_hun_dualhook_a_dashdraw_c
dualhook/default/ga_hun_dualhook_a_snap.ga_hun_dualhook_a_snap_c
dualhook/default/ga_hun_dualhook_aaabb.ga_hun_dualhook_aaabb_c
dualhook/default/ga_hun_dualhook_aabb.ga_hun_dualhook_aabb_c
dualhook/default/ga_hun_dualhook_abb.ga_hun_dualhook_abb_c
heimoshang/ga_hun_heimoshang_a.ga_hun_heimoshang_a_c
heimoshang/ga_hun_heimoshang_a_dash.ga_hun_heimoshang_a_dash_c
heimoshang/ga_hun_heimoshang_a_dashdraw.ga_hun_heimoshang_a_dashdraw_c
heimoshang/ga_hun_heimoshang_a_draw.ga_hun_heimoshang_a_draw_c
heimoshang/ga_hun_heimoshang_aaa.ga_hun_heimoshang_aaa_c
heimoshang/ga_hun_heimoshang_aaaaa.ga_hun_heimoshang_aaaaa_c
heimoshang/ga_hun_heimoshang_aaaaaa.ga_hun_heimoshang_aaaaaa_c
heimoshang/ga_hun_heimoshang_aaaaab.ga_hun_heimoshang_aaaaab_c
heimoshang/ga_hun_heimoshang_aaab.ga_hun_heimoshang_aaab_c
heimoshang/ga_hun_heimoshang_aaabb.ga_hun_heimoshang_aaabb_c
heimoshang/ga_hun_heimoshang_aabb.ga_hun_heimoshang_aabb_c
heimoshang/ga_hun_heimoshang_ab.ga_hun_heimoshang_ab_c
heimoshang/ga_hun_heimoshang_abb.ga_hun_heimoshang_abb_c
horizontalblade/default/ga_hun_horizontal_a.ga_hun_horizontal_a_c
horizontalblade/default/ga_hun_horizontal_a_dash.ga_hun_horizontal_a_dash_c
horizontalblade/default/ga_hun_horizontal_a_dashdraw.ga_hun_horizontal_a_dashdraw_c
horizontalblade/default/ga_hun_horizontal_a_draw.ga_hun_horizontal_a_draw_c
horizontalblade/default/ga_hun_horizontal_a_snap.ga_hun_horizontal_a_snap_c
horizontalblade/default/ga_hun_horizontal_aa.ga_hun_horizontal_aa_c
horizontalblade/default/ga_hun_horizontal_aaa.ga_hun_horizontal_aaa_c
horizontalblade/default/ga_hun_horizontal_aaaa.ga_hun_horizontal_aaaa_c
horizontalblade/default/ga_hun_horizontal_aaab.ga_hun_horizontal_aaab_c
horizontalblade/default/ga_hun_horizontal_aab.ga_hun_horizontal_aab_c
horizontalblade/default/ga_hun_horizontal_ab.ga_hun_horizontal_ab_c
ironblade/default/ga_hun_iron_a.ga_hun_iron_a_c
ironblade/default/ga_hun_iron_a_dash.ga_hun_iron_a_dash_c
ironblade/default/ga_hun_iron_a_dashdraw.ga_hun_iron_a_dashdraw_c
ironblade/default/ga_hun_iron_a_draw.ga_hun_iron_a_draw_c
ironblade/default/ga_hun_iron_aa.ga_hun_iron_aa_c
ironblade/default/ga_hun_iron_aaa.ga_hun_iron_aaa_c
ironblade/default/ga_hun_iron_aaaaa.ga_hun_iron_aaaaa_c
ironblade/default/ga_hun_iron_aaabb.ga_hun_iron_aaabb_c
ironblade/default/ga_hun_iron_aabb.ga_hun_iron_aabb_c
ironblade/default/ga_hun_iron_ab.ga_hun_iron_ab_c
ironblade/default/ga_hun_iron_abb.ga_hun_iron_abb_c
jade/new/ga_hun_jade_a.ga_hun_jade_a_c
jade/new/ga_hun_jade_a_dash.ga_hun_jade_a_dash_c
jade/new/ga_hun_jade_a_dashdraw.ga_hun_jade_a_dashdraw_c
jade/new/ga_hun_jade_a_draw.ga_hun_jade_a_draw_c
jade/new/ga_hun_jade_a_snap.ga_hun_jade_a_snap_c
jade/new/ga_hun_jade_aa.ga_hun_jade_aa_c
jade/new/ga_hun_jade_aaa.ga_hun_jade_aaa_c
jade/new/ga_hun_jade_aaaa.ga_hun_jade_aaaa_c
jade/new/ga_hun_jade_aaaaa.ga_hun_jade_aaaaa_c
jade/new/ga_hun_jade_aaaaaa.ga_hun_jade_aaaaaa_c
jade/new/ga_hun_jade_aaab.ga_hun_jade_aaab_c
jade/new/ga_hun_jade_aaabb.ga_hun_jade_aaabb_c
jade/new/ga_hun_jade_aab.ga_hun_jade_aab_c
jade/new/ga_hun_jade_ab.ga_hun_jade_ab_c
jade/new/ga_hun_jade_abb.ga_hun_jade_abb_c
longblade/air/ga_hun_long_air_a.ga_hun_long_air_a_c
longblade/air/ga_hun_long_air_a_draw.ga_hun_long_air_a_draw_c
longblade/chiren/ga_hun_chiren_a.ga_hun_chiren_a_c
longblade/chiren/ga_hun_chiren_a_draw.ga_hun_chiren_a_draw_c
longblade/chiren/ga_hun_chiren_a_snap.ga_hun_chiren_a_snap_c
longblade/chiren/ga_hun_chiren_aa.ga_hun_chiren_aa_c
longblade/chiren/ga_hun_chiren_aaa.ga_hun_chiren_aaa_c
longblade/chiren/ga_hun_chiren_aaaa.ga_hun_chiren_aaaa_c
longblade/chiren/ga_hun_chiren_aaaabb.ga_hun_chiren_aaaabb_c
longblade/chiren/ga_hun_chiren_aaabb.ga_hun_chiren_aaabb_c
longblade/chiren/ga_hun_chiren_aab.ga_hun_chiren_aab_c
longblade/chiren/ga_hun_chiren_aabb.ga_hun_chiren_aabb_c
longblade/chiren/ga_hun_chiren_ab.ga_hun_chiren_ab_c
longblade/chiren/ga_hun_chiren_abb.ga_hun_chiren_abb_c
longblade/default/ga_hun_long_a.ga_hun_long_a_c
longblade/default/ga_hun_long_a_dash.ga_hun_long_a_dash_c
longblade/default/ga_hun_long_a_dashdraw.ga_hun_long_a_dashdraw_c
longblade/default/ga_hun_long_a_draw.ga_hun_long_a_draw_c
longblade/default/ga_hun_long_a_snap.ga_hun_long_a_snap_c
longblade/default/ga_hun_long_aa.ga_hun_long_aa_c
longblade/default/ga_hun_long_aaa.ga_hun_long_aaa_c
longblade/default/ga_hun_long_aaaa.ga_hun_long_aaaa_c
longblade/default/ga_hun_long_aaaab.ga_hun_long_aaaab_c
longblade/default/ga_hun_long_aaab.ga_hun_long_aaab_c
longblade/default/ga_hun_long_aab.ga_hun_long_aab_c
longblade/default/ga_hun_long_ab.ga_hun_long_ab_c
longblade/jigsaw/ga_hun_jigsaw_a.ga_hun_jigsaw_a_c
longblade/jigsaw/ga_hun_jigsaw_a_snap.ga_hun_jigsaw_a_snap_c
longblade/jigsaw/ga_hun_jigsaw_aa.ga_hun_jigsaw_aa_c
longblade/jigsaw/ga_hun_jigsaw_aaa.ga_hun_jigsaw_aaa_c
longblade/jigsaw/ga_hun_jigsaw_aaaa.ga_hun_jigsaw_aaaa_c
longblade/jigsaw/ga_hun_jigsaw_aaab.ga_hun_jigsaw_aaab_c
longblade/jigsaw/ga_hun_jigsaw_air_a.ga_hun_jigsaw_air_a_c
longblade/jigsaw/ga_hun_jigsaw_air_a_draw.ga_hun_jigsaw_air_a_draw_c
luanying/default/ga_hun_luanying_aaa.ga_hun_luanying_aaa_c
pojun/ga_hun_pojun_a.ga_hun_pojun_a_c
pojun/ga_hun_pojun_a_dash.ga_hun_pojun_a_dash_c
pojun/ga_hun_pojun_a_dashdraw.ga_hun_pojun_a_dashdraw_c
pojun/ga_hun_pojun_a_draw.ga_hun_pojun_a_draw_c
pojun/ga_hun_pojun_a_snap.ga_hun_pojun_a_snap_c
pojun/ga_hun_pojun_aaa.ga_hun_pojun_aaa_c
pojun/ga_hun_pojun_aaaa.ga_hun_pojun_aaaa_c
pojun/ga_hun_pojun_aaab.ga_hun_pojun_aaab_c
pojun/ga_hun_pojun_aab.ga_hun_pojun_aab_c
pojun/ga_hun_pojun_ab.ga_hun_pojun_ab_c
shachiability/huoliuxing/ga_hun_huoliuxing_aa.ga_hun_huoliuxing_aa_c
shachiability/huoliuxing/ga_hun_huoliuxing_aaa.ga_hun_huoliuxing_aaa_c
shachiability/mojian/ga_hun_mojian_a.ga_hun_mojian_a_c
shachiability/mojian/ga_hun_mojian_a_short.ga_hun_mojian_a_short_c
shachiability/mojian/ga_hun_mojian_aa.ga_hun_mojian_aa_c
shachiability/mojian/ga_hun_mojian_aaa.ga_hun_mojian_aaa_c
shuangyue/default/ga_hun_shuangyue_a.ga_hun_shuangyue_a_c
shuangyue/default/ga_hun_shuangyue_a_dash.ga_hun_shuangyue_a_dash_c
shuangyue/default/ga_hun_shuangyue_a_dashdraw.ga_hun_shuangyue_a_dashdraw_c
shuangyue/default/ga_hun_shuangyue_a_draw.ga_hun_shuangyue_a_draw_c
shuangyue/default/ga_hun_shuangyue_a_snap.ga_hun_shuangyue_a_snap_c
shuangyue/default/ga_hun_shuangyue_aa.ga_hun_shuangyue_aa_c
shuangyue/default/ga_hun_shuangyue_aaa.ga_hun_shuangyue_aaa_c
shuangyue/default/ga_hun_shuangyue_aaaa.ga_hun_shuangyue_aaaa_c
shuangyue/default/ga_hun_shuangyue_aaaaa.ga_hun_shuangyue_aaaaa_c
shuangyue/default/ga_hun_shuangyue_aaaaaa.ga_hun_shuangyue_aaaaaa_c
shuangyue/default/ga_hun_shuangyue_aaabb.ga_hun_shuangyue_aaabb_c
shuangyue/default/ga_hun_shuangyue_aabb.ga_hun_shuangyue_aabb_c
shuangyue/default/ga_hun_shuangyue_ab.ga_hun_shuangyue_ab_c
snakedual/attack/ga_hun_snakedual_a.ga_hun_snakedual_a_c
snakedual/attack/ga_hun_snakedual_a_dash.ga_hun_snakedual_a_dash_c
snakedual/attack/ga_hun_snakedual_a_fast.ga_hun_snakedual_a_fast_c
snakedual/attack/ga_hun_snakedual_a_snap.ga_hun_snakedual_a_snap_c
snakedual/attack/ga_hun_snakedual_aaa.ga_hun_snakedual_aaa_c
snakedual/attack/ga_hun_snakedual_ab.ga_hun_snakedual_ab_c
snakedual/attack/ga_hun_snakedual_aba.ga_hun_snakedual_aba_c
snakedual/attack/ga_hun_snakedual_abaa.ga_hun_snakedual_abaa_c
snakedual/attack/ga_hun_snakedual_abab.ga_hun_snakedual_abab_c
snakedual/attack/ga_hun_snakedual_ababa.ga_hun_snakedual_ababa_c
snakedual/attack/ga_hun_snakedual_ababaa.ga_hun_snakedual_ababaa_c
snakedual/attack/ga_hun_snakedual_ababb.ga_hun_snakedual_ababb_c
tangblade/default/air/ga_hun_tang_air_a.ga_hun_tang_air_a_c
tangblade/default/air/ga_hun_tang_air_a_draw.ga_hun_tang_air_a_draw_c
tangblade/default/ga_hun_tang_a.ga_hun_tang_a_c
tangblade/default/ga_hun_tang_a_dash.ga_hun_tang_a_dash_c
tangblade/default/ga_hun_tang_a_dashdraw.ga_hun_tang_a_dashdraw_c
tangblade/default/ga_hun_tang_a_draw.ga_hun_tang_a_draw_c
tangblade/default/ga_hun_tang_a_snap.ga_hun_tang_a_snap_c
tangblade/default/ga_hun_tang_aaa.ga_hun_tang_aaa_c
tangblade/default/ga_hun_tang_aaaaa.ga_hun_tang_aaaaa_c
tangblade/default/ga_hun_tang_aaaaaa.ga_hun_tang_aaaaaa_c
tangblade/default/ga_hun_tang_aaaaab.ga_hun_tang_aaaaab_c
tangblade/default/ga_hun_tang_aaabb.ga_hun_tang_aaabb_c
tangblade/default/ga_hun_tang_aabb.ga_hun_tang_aabb_c
tangblade/default/ga_hun_tang_ab.ga_hun_tang_ab_c
tangblade/default/ga_hun_tang_abb.ga_hun_tang_abb_c
tangblade/horsecartcombat/ga_hun_tang_horsecartcombat_l_a.ga_hun_tang_horsecartcombat_l_a_c
tangblade/horsecartcombat/ga_hun_tang_horsecartcombat_l_aaa.ga_hun_tang_horsecartcombat_l_aaa_c
tangblade/horsecartcombat/ga_hun_tang_horsecartcombat_l_aaaaa.ga_hun_tang_horsecartcombat_l_aaaaa_c
tangblade/horsecartcombat/ga_hun_tang_horsecartcombat_r_a.ga_hun_tang_horsecartcombat_r_a_c
tangblade/horsecartcombat/ga_hun_tang_horsecartcombat_r_aaaaa.ga_hun_tang_horsecartcombat_r_aaaaa_c
woodensword/defaulthun/ga_hun_woodensword_a.ga_hun_woodensword_a_c
woodensword/defaulthun/ga_hun_woodensword_a_dash.ga_hun_woodensword_a_dash_c
woodensword/defaulthun/ga_hun_woodensword_a_dashdraw.ga_hun_woodensword_a_dashdraw_c
woodensword/defaulthun/ga_hun_woodensword_a_draw.ga_hun_woodensword_a_draw_c
woodensword/defaulthun/ga_hun_woodensword_a_snap.ga_hun_woodensword_a_snap_c
woodensword/defaulthun/ga_hun_woodensword_aaaa.ga_hun_woodensword_aaaa_c
woodensword/defaulthun/ga_hun_woodensword_aaaaa.ga_hun_woodensword_aaaaa_c
woodensword/defaulthun/ga_hun_woodensword_aaab.ga_hun_woodensword_aaab_c
woodensword/defaulthun/ga_hun_woodensword_aaabb.ga_hun_woodensword_aaabb_c
woodensword/defaulthun/ga_hun_woodensword_aab.ga_hun_woodensword_aab_c
woodensword/defaulthun/ga_hun_woodensword_aabb.ga_hun_woodensword_aabb_c
woodensword/defaulthun/ga_hun_woodensword_ab.ga_hun_woodensword_ab_c
woodensword/defaulthun/ga_hun_woodensword_abb.ga_hun_woodensword_abb_c
woodensword/defaulthun/ga_hun_woodensword_air_a.ga_hun_woodensword_air_a_c
woodensword/defaulthun/ga_hun_woodensword_air_a_draw.ga_hun_woodensword_air_a_draw_c
yanyuedao/ga_hun_yanyuedao_a_dash.ga_hun_yanyuedao_a_dash_c
yanyuedao/ga_hun_yanyuedao_aa.ga_hun_yanyuedao_aa_c
yanyuedao/ga_hun_yanyuedao_aaa.ga_hun_yanyuedao_aaa_c
yanyuedao/ga_hun_yanyuedao_aaaa.ga_hun_yanyuedao_aaaa_c
zhanmablade/ga_hun_zhanma_a.ga_hun_zhanma_a_c
zhanmablade/ga_hun_zhanma_a_dash.ga_hun_zhanma_a_dash_c
zhanmablade/ga_hun_zhanma_a_dashdraw.ga_hun_zhanma_a_dashdraw_c
zhanmablade/ga_hun_zhanma_a_draw.ga_hun_zhanma_a_draw_c
zhanmablade/ga_hun_zhanma_a_snap.ga_hun_zhanma_a_snap_c
zhanmablade/ga_hun_zhanma_aa.ga_hun_zhanma_aa_c
zhanmablade/ga_hun_zhanma_aaa.ga_hun_zhanma_aaa_c
zhanmablade/ga_hun_zhanma_aaaa.ga_hun_zhanma_aaaa_c
zhanmablade/ga_hun_zhanma_aaab.ga_hun_zhanma_aaab_c
zhanmablade/ga_hun_zhanma_aab.ga_hun_zhanma_aab_c
zhanmablade/ga_hun_zhanma_ab.ga_hun_zhanma_ab_c
zimingjian/new/ga_hun_zimingjian_new_a.ga_hun_zimingjian_new_a_c
zimingjian/new/ga_hun_zimingjian_new_a_dash.ga_hun_zimingjian_new_a_dash_c
zimingjian/new/ga_hun_zimingjian_new_a_snap.ga_hun_zimingjian_new_a_snap_c
zimingjian/new/ga_hun_zimingjian_new_aa.ga_hun_zimingjian_new_aa_c
zimingjian/new/ga_hun_zimingjian_new_aaa.ga_hun_zimingjian_new_aaa_c
zimingjian/new/ga_hun_zimingjian_new_aaaaa.ga_hun_zimingjian_new_aaaaa_c
zimingjian/new/ga_hun_zimingjian_new_aaabb.ga_hun_zimingjian_new_aaabb_c
zimingjian/new/ga_hun_zimingjian_new_aabb.ga_hun_zimingjian_new_aabb_c
zimingjian/new/ga_hun_zimingjian_new_ab.ga_hun_zimingjian_new_ab_c
zimingjian/new/ga_hun_zimingjian_new_abb.ga_hun_zimingjian_new_abb_c]=]):gmatch('%S+') do routes[path]=true end
 local prefixes='/pbzcombatasset/actordata/players/hun/abilities/'
 local function enabled(s)
  return not (s.trip or s.wide or s.transient or s.passive or s.bell or a.studio or a.lock or a.pendingPhoto or s.leaving or s.fault51)
 end
 local function profile(key)
  if key:find('pojun',1,true) or key:find('zhanmablade',1,true) or key:find('yanyuedao',1,true) then return 1.5,.16,1.0,'heavy' end
  if key:find('doublebalde',1,true) or key:find('snakedual',1,true) or key:find('dualhook',1,true) then return .42,.083,.32,'dual' end
  return .65,.112,.48,'blade'
 end
 function B.attack(s,ab,tl)
  if not enabled(s) or not same(tl:GetOuter(),ab) then return end
  local key=ab:GetClass():GetFullName():lower():match('^%S+ (.+)$')
  if not key or key:sub(1,#prefixes)~=prefixes then return end
  key=key:sub(#prefixes+1)
  if not routes[key] then s.strike51=nil;return end
  local t=a.gs:GetRealTimeSeconds(s.p)
  local old=s.strike51
  if old and same(old.ab,ab) and same(old.tl,tl) and t-old.t<.065 then return end
  local kick,span,zoom,family=profile(key)
  s.strike51={ab=ab,tl=tl,t=t,kick=kick,span=span,zoom=zoom,family=family}
  s.gearNext=0;s.check51=0
  if (s.swings51 or 0)<4 then
   log('FP51 swing '..family..' '..key:match('[^%.]+$'));s.swings51=(s.swings51 or 0)+1
  end
 end
 local function pulse(s,t,kick,span,zoom,kind)
  if not enabled(s) or t<(s.cool51 or -1) then return end
  s.cool51=t+math.max(.085,span*.78)
  local ray=s.ray51
  s.pulse51={t=t,hand=ray and ray.i,ax=ray and ray.x,ay=ray and ray.y,
    lens=s.lens51,hold=span>=.15 and .040 or .022,kick=kick,span=span,zoom=zoom,side=clamp(-(s.swipe51 or 0)*.00038,-.27,.27)}
  s.count51=(s.count51 or 0)+1
  if s.count51<=6 then log('FP51 impact '..kind..' cm='..kick) end
 end
 function B.guard(s)
  s.strike51=nil
  pulse(s,a.gs:GetRealTimeSeconds(s.p),1.2,.14,.8,'guard')
 end
 local function tagReject(tags)
  if not tags then return false end
  local list=tags.GameplayTags
  if not list then return false end
  for i=1,math.min(#list,24) do
   local row=list[i]
   local n=name(row.TagName):lower()
   if n:find('burn',1,true) or n:find('periodic',1,true) or n:find('poison',1,true) or n:find('%.dot') or n:find('projectile',1,true) then return true end
  end
  return false
 end
 function B.hit(s,who,amount,tags,effect)
  local w=s.strike51
  if not w or w.spent or not enabled(s) or s.tracking then return end
  local n=amount:get()
  if type(n)~='number' or not (n>0 and n<math.huge) then return end
  local t=a.gs:GetRealTimeSeconds(s.p)
  if t<w.t or t-w.t>1.65 or t<(s.cool51 or -1) then return end
  local target=who:get()
  if not valid(target) or same(target,s.p) or not same(target:GetWorld(),s.world) then return end
  local lib=s.gas51
  if not valid(lib) then lib=StaticFindObject('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary');s.gas51=lib end
  local ctx=effect:get()
  if not ctx or not valid(lib) or not same(lib:EffectContextGetOriginalInstigatorActor(ctx),s.p) then return end
  if not valid(w.ab) or not valid(w.tl) or not same(w.ab:GetAvatarActorFromActorInfo(),s.p) or not w.ab:IsPlayingTimeline(w.tl) then return end
  if tags then
   local ok,deny=pcall(tagReject,tags:get())
   if not ok or deny then return end
  end
  if not lib:EffectContextHasHitResult(ctx) then
   if not s.nohit51 then s.nohit51=true;log('FP51 no contact data; impulse skipped') end
   return
  end
  local v,p=target:K2_GetActorLocation(),s.p:K2_GetActorLocation()
  if (v.X-p.X)^2+(v.Y-p.Y)^2+(v.Z-p.Z)^2>600^2 then return end
  w.spent=true
  pulse(s,t,w.kick,w.span,w.zoom,w.family)
 end
 -- A half-cosine attack, short resistance plateau, soft release. No timer per hit.
 function B.sample(s,t)
  s.kick51=0;s.zoom51=0;s.side51=0
  if not enabled(s) or (s.tracking and s.tracking~='perfect-guard') then
   s.pulse51=nil;s.strike51=nil;return
  end
  local w=s.strike51
  if w and (t<w.t or t-w.t>1.65) then s.strike51=nil end
  local q=s.pulse51
  if not q then return end
  local u=(t-q.t)/q.span
  if u<0 or u>=1 then s.pulse51=nil;return end
  local v=clamp(math.min(u/.2,(1-u)/.62),0,1)
  v=v*v*(3-2*v)
  s.kick51=v*q.kick;s.zoom51=v*q.zoom;s.side51=v*q.side
 end
 -- FPWeapon19: hand projection belongs to the visible body, not the combat lens.
 local retries={}
 local function restore(o)
  if valid(o) and o.FirstPersonPrimitiveType==1 then
   o:SetFirstPersonPrimitiveType(0)
   assert(o.FirstPersonPrimitiveType~=1,'weapon projection restore not confirmed')
  end
 end
 local function retain(s,id,r)
  return s.handGear and same(s.handGear[id],r) and not s.rows[id] and visible(r)
   and r.bRenderInMainPass and r.FirstPersonPrimitiveType==1
 end
 local function prune(s,all)
  local count=0
  for id,o in pairs(s.render51 or {}) do
   local ok,keep=false,false
   if not all then ok,keep=pcall(retain,s,id,o) end
   if not ok or not keep then
    if not pcall(restore,o) then retries[id]={o=o,n=0} end
    s.render51[id]=nil
   else count=count+1 end
  end
  return count
 end
 function B.forgetWorld() retries={} end
 function B.service()
  for id,r in pairs(retries) do
   r.n=r.n+1
   if pcall(restore,r.o) then retries[id]=nil
   elseif r.n>=30 then retries[id]=nil;log('FP51 restore failed id='..tostring(id)) end
  end
 end
 local function releaseLens(s)
  if s.applied51 and s.cam then
   if pcall(function()s.cam:SetEnableFirstPersonFieldOfView(false)end) then s.applied51=nil end
  end
  s.extra51=0;s.brace51=0;s.ray51=nil;s.lens51=nil;s.prev51=nil;s.swipe51=nil;s.check51=0
 end
 function B.release(s)
  releaseLens(s)
  prune(s,true)
  if s.render51 and not next(s.render51) then s.render51=nil end
 end
 local function admit(s,id,o)
  if retries[id] or not valid(o) or not visible(o) or not o.bRenderInMainPass or s.rows[id] then return end
  if s.mod and (same(o,s.IceIdleProp) or same(o,s.IdleAccessory1) or same(o,s.IdleAccessory2) or same(o,s.IdleAccessory3)) then return end
  local mode=o.FirstPersonPrimitiveType
  if mode~=0 then return end
  -- Render flag only. No reparenting, live transform, collision, visibility or bone changes.
  s.render51[id]=o
  o:SetFirstPersonPrimitiveType(1)
  if o.FirstPersonPrimitiveType~=1 then error('weapon mode unavailable') end
 end
 local function hand(m,right)
  if right then return socket(m,'SC_wp_r') or socket(m,'weapon_r') or socket(m,'hand_r') or socket(m,'Bip001_R_Hand') end
  return socket(m,'SC_wp_l') or socket(m,'weapon_l') or socket(m,'hand_l') or socket(m,'Bip001_L_Hand')
 end
 -- Reframe the grip at the edge of the screen, not the world or the lock target.
 local function frame(s,x,r,fov,dt)
  if not s.hands51 then
   local h={}
   for i=1,2 do local k=hand(s.m,i==1);if k then h[#h+1]=k end end
   s.hands51=h
  end
  local yaw,pitch=math.rad(r.Yaw),math.rad(r.Pitch)
  local c,d,e,f=math.cos(yaw),math.sin(yaw),math.cos(pitch),math.sin(pitch)
  local tan=math.tan(math.rad(fov*.5))
  local edge,vel,weight=0,0,-1
  local best=s.ray51 or {}
  best.i=nil
  local pulse=s.pulse51
  local brace=0
  local prev=s.prev51 or {}
  for i,k in ipairs(s.hands51) do
   local p=s.m:GetSocketLocation(k)
   local a1,b,z=p.X-x.X,p.Y-x.Y,p.Z-x.Z
   local front,lat=a1*c+b*d,b*c-a1*d
   local depth=front*e+z*f
   if depth>6 and depth<170 then
    local border=math.max(math.abs(lat),math.abs(z*e-front*f)*1.78)/(depth*tan)
    if border<2.4 then edge=math.max(edge,clamp((border-.61)/.5,0,1)) end
    local nx,ny=lat/depth,(z*e-front*f)/depth
    local mag=nx*nx+ny*ny
    if pulse and pulse.hand==i and pulse.lens and mag>.04 then
     -- Radial hold only: preserve projected grip distance, never rotate the aim.
     local age=s.at-pulse.t
     local w=clamp((pulse.hold+.037-age)/.037,0,1)
     local norm=pulse.ax^2+pulse.ay^2
     if w>0 and norm>.04 and mag<5 then
      local ratio=(nx*pulse.ax+ny*pulse.ay)/norm
      if ratio>.55 and ratio<1.65 then
       local lens=math.deg(2*math.atan(math.tan(math.rad(pulse.lens*.5))*ratio))
       brace=clamp(lens-(fov+(s.extra51 or 0)),-3,3)*w
      end
     end
    end
    local speed=math.abs(lat-(prev[i] or lat))
    if mag<5 and speed>weight then
     best.i=i;best.x=nx;best.y=ny;weight=speed
    end
    if prev[i] and dt>.001 then
     local v=(lat-prev[i])/dt
     if math.abs(v)>math.abs(vel) then vel=v end
    end
    prev[i]=lat
   else prev[i]=nil end
  end
  s.ray51=best;s.brace51=brace;s.prev51=prev;s.swipe51=vel
  return edge
 end
 function B.render(s,x,r,fov,now)
  local dt=clamp(now-(s.time51 or now-.016),0,.05);s.time51=now
  if not s.bodyVisible or s.wide or s.transient or s.suppress or a.studio then
   if s.render51 or s.applied51 then B.release(s) end
   return
  end
  s.render51=s.render51 or {}
  local count=prune(s,false)
  for id,o in pairs(s.handGear or {}) do
   if not s.render51[id] and not (s.rejected19 and s.rejected19[id] and s.rejected19[id]==s.gearNext) then
    local ok,err=pcall(admit,s,id,o)
    if not ok then
     -- Failed optional components wait for the next bounded gear scan.
     s.rejected19=s.rejected19 or {};s.rejected19[id]=s.gearNext
     if s.render51[id] then
      if not pcall(restore,o) then retries[id]={o=o,n=0} end
      s.render51[id]=nil
     end
     if not s.warnWeapon19 then s.warnWeapon19=true;log('FPWeapon19 skipped '..tostring(err)) end
    elseif s.render51[id] then
     count=count+1
     if (s.paired19 or 0)<8 then
      s.paired19=(s.paired19 or 0)+1
      local read,tag=pcall(function()return o:GetFullName()end)
      log('FPWeapon19 paired '..(read and tostring(tag):sub(-140) or tostring(id)))
     end
    end
   end
  end
  if count==0 and s.strike51 and now-s.strike51.t>.16 and not s.miss51 then
   log('FP51 no paired hand renderer; native projection retained');s.miss51=true
  end
  if count==0 or not enabled(s) or s.tracking or not (s.fighting or s.strike51 or s.applied51) then
   if s.applied51 then releaseLens(s) end
   return
  end
  s.brace51=0
  local goal=0
  if s.fighting or s.strike51 then
   local border=frame(s,x,r,fov,dt)
   local w=s.strike51
   local push=w and clamp((.74-(now-w.t))/.32,0,1) or 0
   goal=5+border*4+push*3
  end
  local prev=s.extra51 or 0
  s.extra51=prev+(goal-prev)*(1-math.exp(-dt*(goal>prev and 15 or 9)))
  if goal==0 and s.extra51<.1 then releaseLens(s);return end
  s.lens51=clamp(fov+s.extra51-s.zoom51*1.35+s.brace51,65,110)
  s.cam:SetFirstPersonFieldOfView(s.lens51)
  if not s.applied51 then
   s.applied51=true;s.cam:SetEnableFirstPersonFieldOfView(true)
   if not s.first51 then s.first51=true;log('FP51 paired renderers='..count..' dynamic FOV') end
  end
 end
 return B
end
