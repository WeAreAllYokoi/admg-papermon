// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>
/// How many bytes follow each script command, from Emerald Expansion's asm/macros/event.inc. The commands whose length depends on what
/// they're given (givemon and dynmultichoice) aren't here.
/// </summary>
internal static class ScriptLengths
{
    public static readonly Dictionary<string, int> Commands = Read(new()
    {
        [0] = """
            NOP NOP1 END RETURN RETURNRAM ENDRAM WAITSTATE DOTIMEBASEDEVENTS GETTIME WAITSE WAITFANFARE FADEDEFAULTBGM GETPARTYSIZE
            FACEPLAYER DOTRAINERBATTLE GOTOPOSTBATTLESCRIPT GOTOBEATENSCRIPT WAITMESSAGE CLOSEMESSAGE LOCKALL LOCK RELEASEALL RELEASE
            WAITBUTTONPRESS DRAWBOX HIDEMONPIC CHOOSECONTESTMON STARTCONTEST SHOWCONTESTRESULTS CONTESTLINKTRANSFER HIDEMONEYBOX
            UPDATEMONEYBOX CHECKPLAYERGENDER RESETWEATHER DOWEATHER WAITDOORANIM SHOWELEVMENU DOWILDBATTLE HIDECOINSBOX UPDATECOINSBOX
            WAITMONCRY UNLOADHELP SIGNMSG NORMALMSG TRYWONDERCARDSCRIPT TURNROTATINGTILEOBJECTS FREEROTATINGTILEPUZZLE
            SELECTAPPROACHINGTRAINER LOCKFORTRAINER CLOSEBRAILLEMESSAGE
            """,
        [1] = """
            GOTO_STD CALL_STD SETMYSTERYEVENTSTATUS FADEOUTBGM FADEINBGM SHOWCONTESTPAINTING BUFFERLEADMONSPECIESNAME FADESCREEN
            ANIMATEFLASH SETSTEPCALLBACK INCREMENTGAMESTAT TEXTCOLOR
            """,
        [2] = """
            GOTO_STD_IF CALL_STD_IF LOAD_BYTE COPYLOCAL COMPARE_LOCAL_TO_LOCAL COMPARE_LOCAL_TO_VALUE SPECIAL DELAY SETFLAG CLEARFLAG
            CHECKFLAG PLAYSE PLAYFANFARE SAVEBGM FADENEWBGM WARPHOLE CHECKITEMTYPE ADDDECORATION REMOVEDECORATION CHECKDECOR
            CHECKDECORSPACE WAITMOVEMENT REMOVEOBJECT ADDOBJECT CHECKTRAINERFLAG SETTRAINERFLAG CLEARTRAINERFLAG COPYOBJECTXYTOPERM
            YESNOBOX GIVEEGG CHECKFIELDMOVE PLAYSLOTMACHINE RANDOM SHOWMONEYBOX GETPOKENEWSACTIVE FADESCREENSPEED SETFLASHLEVEL
            DOFIELDEFFECT WAITFIELDEFFECT SETWEATHER TURNVOBJECT CHECKCOINS ADDCOINS REMOVECOINS SHOWCOINSBOX SETMODERNFATEFULENCOUNTER
            CHECKMODERNFATEFULENCOUNTER SETWORLDMAPFLAG MOVEROTATINGTILEOBJECTS INITROTATINGTILEPUZZLE FADESCREENSWAPBUFFERS HIDEFOLLOWER
            """,
        [3] = """
            PLAYBGM TURNOBJECT SETOBJECTMOVEMENTTYPE BUFFERSPECIESNAME BUFFERPARTYMONNICK BUFFERITEMNAME BUFFERDECORATIONNAME
            BUFFERMOVENAME BUFFERNUMBERSTRING BUFFERSTDSTRING SETBERRYTREE SETFIELDEFFECTARGUMENT BUFFERBOXNAME SETMONMETLOCATION
            BUFFERTRAINERCLASSNAME BUFFERTRAINERNAME BUFFERCONTESTNAME
            """,
        [4] = """
            CALL GOTO SETVAR ADDVAR SUBVAR COPYVAR SETORCOPYVAR COMPARE_VAR_TO_VALUE COMPARE_VAR_TO_VAR CALLNATIVE GOTONATIVE SPECIALVAR
            INITCLOCK GETPLAYERXY ADDITEM REMOVEITEM CHECKITEMSPACE CHECKITEM ADDPCITEM CHECKPCITEM WAITMOVEMENTAT REMOVEOBJECTAT
            ADDOBJECTAT SHOWOBJECTAT HIDEOBJECTAT MESSAGE MULTICHOICE ERASEBOX DRAWBOXTEXT SHOWMONPIC BRAILLEMESSAGE SETMONMOVE POKEMART
            POKEMARTDECORATION POKEMARTDECORATION2 ADDMONEY REMOVEMONEY CHECKMONEY MESSAGEAUTOSCROLL SETRESPAWN PLAYMONCRY
            SETMAPLAYOUTINDEX RESETOBJECTSUBPRIORITY OPENDOOR CLOSEDOOR SETDOOROPEN SETDOORCLOSED SETVADDRESS VGOTO VCALL VMESSAGE
            VBUFFERMESSAGE LOADHELP MESSAGEINSTANT POKENAVCALL GETBRAILLESTRINGWIDTH
            """,
        [5] = """
            GOTO_IF CALL_IF LOAD_WORD SETPTR LOADBYTEFROMPTR SETPTRBYTE COMPARE_LOCAL_TO_PTR COMPARE_PTR_TO_LOCAL COMPARE_PTR_TO_VALUE
            MULTICHOICEDEFAULT MULTICHOICEGRID BUFFERSTRING SETOBJECTSUBPRIORITY VGOTO_IF VCALL_IF VBUFFERSTRING COMPAREHIDDENVAR
            BUFFERITEMNAMEPLURAL
            """,
        [6] = """
            APPLYMOVEMENT SETOBJECTXY SETOBJECTXYPERM DYNMULTIPUSH
            """,
        [7] = """
            WARP WARPSILENT WARPDOOR WARPTELEPORT SETWARP SETDYNAMICWARP SETDIVEWARP SETHOLEWARP ADDELEVMENUITEM SETESCAPEWARP
            WARPSPINENTER WARPMOSSDEEPGYM WARPWHITEFADE
            """,
        [8] = """
            COPYBYTE COMPARE_PTR_TO_PTR APPLYMOVEMENTAT SETMETATILE
            """,
        [9] = """
            CREATEVOBJECT
            """,
        [10] = """
            SETWILDBATTLE
            """,
        [44] = """
            TRAINERBATTLE
            """,
    });

    /// <summary>What follows the address in a call to these functions of the game, which read it themselves.</summary>
    public static readonly Dictionary<string, int> Natives = Read(new()
    {
        [1] = """
            BufferFirstLiveMonNickname ScriptShowItemDescription Script_SetDifficulty Script_EndTrainerCanSeeIf FacilityTrainerBattle
            DoFacilityTrainerBattle ChooseBoxMon PickPartyMon ScrCmd_setstartingstatus ScrCmd_safari_enter ScrCmd_setsafariwarpstate
            ScrCmd_safari_exit ScriptHideNPCFollower
            """,
        [2] = """
            HasGigantamaxFactor ToggleGigantamaxFactor Script_SetKO CheckTeraType IsFollowerFieldMoveUser ScrCmd_removeallitem
            MapPreviewScript ScriptChangeFollowerNPCBattlePartner NativeVsSeekerRematchId ScrCmd_setmoverelearnerstate
            StartWildBattleWithOWE OWEApproachForBattle Script_GiveRandomBerry Scrcmd_checkspecies Scrcmd_checkspecies_choose
            """,
        [3] = """
            CanHyperTrain HyperTrain SetTeraType ScrCmd_setstaticoutbreak ScrCmd_getmassoutbreakdata
            ADMG_ScriptWriteFeatureFlag
            """,
        [4] = """
            ScrCmd_getrandomitem ScriptSetDynamicAiFunc ScriptSetDynamicAiSwitchFunc ScriptSetDynamicAiMonChoiceFunc Script_SetStatus1
            GetDirectionToFaceScript ScrCmd_adddays ScrCmd_addhours ScrCmd_addminutes ScrCmd_fwdweekday Scrcmd_getsetpokedexflag
            Scrcmd_getobjectfacingdirection SetSpeaker ScriptFaceEachOther SetOverworldObjectSpecies
            """,
        [6] = """
            ScrCmd_setvarword ScrCmd_checkobjectat
            """,
        [8] = """
            ScrCmd_getrandomspecies NativeFunc_SetMetatileInRange GetDaycareGraphics ScrCmd_fwdtime ScrCmd_getobjectxy
            """,
        [10] = """
            ScriptCreateFollowerNPC ScriptSetFollowerNPC
            """,
        [12] = """
            ScrCmd_addtime
            """,
        [16] = """
            ScriptSetTotemBoost
            """,
        [18] = """
            SetMultiTrainerBattle ScrCmd_editoutbreak
            """,
        [19] = """
            ScrCmd_setdynamicoutbreak
            """,
        [24] = """
            ScrCmd_bringxpicky
            """,
    });

    private static Dictionary<string, int> Read(Dictionary<int, string> names) =>
        names.SelectMany(n => n.Value.Split((char[])[' ', '\n', '\r'], StringSplitOptions.RemoveEmptyEntries).Select(name => (name, n.Key))).ToDictionary(n => n.name, n => n.Key);
}
