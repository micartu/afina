namespace AfinApp.ApiService.Tests.Features.Transactions;

/// <summary>The sample bank export used throughout the import tests.</summary>
public static class TestCsv
{
    public const string Header =
        "date,time,account,amount,currency,original amount,original currency,category,parent,payee,location,project,notes";

    public const string Sample = Header + """


    2026-11-07,17:07,Credit,-149.00,RUB,,,VPN/Internet,,michael,Y.M*PHANTOM 9360,VPN NIZHNEVARTOVS RUS
    2026-11-07,14:29,Credit,-1275.00,RUB,,,Renovation,,jury,EKONOMSTROY 9710,RAMENSKOE RUS
    2026-11-07,10:33,Credit,-700.00,RUB,,,Renovation,,jury,KREPEZH Lyubercy 9710,RUS
    2026-11-06,12:16,AN-Credit,-447.00,RUB,,,Food,,alina,AV AZBUKAVKUSA 9406,MOSCOW RUS
    2026-11-06,07:46,AN-Credit,-335.00,RUB,,,FoodElite,,alina,VV_8438_KCO_2 9406,MOSCOW RUS
    2026-11-05,11:56,AN-Credit,-578.00,RUB,,,beauty,,alina,VV_8438_1 9406,MOSCOW RUS
    2026-11-05,07:43,AN-Credit,-474.00,RUB,,,FoodElite,,alina,VV_8438_KCO_3 9406,MOSCOW RUS
    2026-11-04,17:21,AN-Credit,-349.97,RUB,,,Food,,alina,PYATEROCHKA 9406,10378 MOSCOW RUS
    2026-11-03,16:52,Credit,-286.96,RUB,,,Food-parents,,jury,PYATEROCHKA 9710,28302 Ramenskoe RUS
    2026-11-03,12:53,AN-Credit,-460.00,RUB,,,FoodElite,,alina,SURF COFFEE X 9406,SLAVA MOSCOW RUS
    2026-11-03,07:51,AN-Credit,-744.00,RUB,,,FoodElite,,alina,VV_8438_KCO_3 9406,MOSCOW RUS
    2026-11-02,14:20,Credit,-213.00,RUB,,,Renovation,,jury,9710,LEMANAPROGPB020 MOSKVA RUS
    2026-11-02,11:05,AN-Credit,-1100.00,RUB,,,beauty,,alina,TN-CLOUD 9406,SANKT-PETERBU RUS
    2026-11-02,07:51,AN-Credit,-409.00,RUB,,,FoodElite,,alina,VV_8438_KCO_3 9406,MOSCOW RUS
    2026-11-02,07:26,Credit,-1063.00,RUB,,,Electronics,,michael,Aliexpress Moscow 0853,RUS
    2026-11-01,14:51,Credit,-59.00,RUB,,,Food-parents,,jury,CH50527 Lyubercy 9710,RUS
    2026-11-01,13:59,Credit,-319.29,RUB,,,Food,,michael,VERNYJ 1413 9360,MOSCOW RUS
    2026-11-01,13:41,Credit,-814.00,RUB,,,Food,,michael,CH77041 9360,MOSCOW RUS
    2026-11-01,11:56,Credit,-61.00,RUB,,,FoodElite,,michael,VV_KKM 1425.7 9360,MOSCOW RUS
    2026-11-01,11:35,Credit,-2288.00,RUB,,,Electronics,,michael,Aliexpress Moscow 0853,RUS

    2026-11-06,16:07,GazFourteenPersTwoMonth,10000.00,RUB,,,Income,,alina,,return

    2026-11-07,16:07,GazFourteenPersTwoMonth,19000.00,RUB,,,,,,Transfer In,No project,
    2026-11-07,16:07,Sovok,-19000.00,RUB,,,,,,Transfer Out,No project,

    2026-11-06,16:07,GazFourteenPersTwoMonth,178765.05,RUB,,,,,,Transfer In,No project,
    2026-11-06,16:07,Gaz,-178765.05,RUB,,,,,,Transfer Out,No project,

    2026-11-06,16:07,Sovok,134000.00,RUB,,,,,,Transfer In,No project,
    2026-11-06,16:07,Gaz,-134000.00,RUB,,,,,,Transfer Out,No project,

    2026-11-06,16:07,Gaz,312765.05,RUB,,,Income,,michael,,BORK
    """;
}
